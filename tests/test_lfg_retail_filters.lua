local stub = require("stub")
local LR = require("lfgretail")
local FW = require("lfgfind")

-- Retail's group finder: the Mythic+ filters (regions, room, lust, leader) and what they hide.

local G = FW.G
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(8) end
local function open(groups, spec, before)
    spec = spec or {}
    spec.groups = groups
    local DUI = stub.Load({ game = "retail", before = function(...) FW.world(spec)(...); if before then before() end end })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    click(R.rail.rows["find:2"])
    local page = R.frame.pages.find
    page:SetSize(page.win:GetWidth() - 212, page.win:GetHeight() - 63)
    page.table:Layout()
    FW.Answer()
    return R, page, DUI
end
local function order(page) local out = {} for _, d in ipairs(page.table.rows) do out[#out + 1] = d.id end return table.concat(out, " ") end
local function row(page, id) for i, d in ipairs(page.table.rows) do if d.id == id then return page.table:Row(i) end end end
local function pick(page, key)
    for _, p in ipairs(page.panel.body.pieces) do for _, b in ipairs(p.picks or {}) do if b:IsShown() and b.key == key then return b end end end
end
local function has(text, want) T.truthy(string.find(text or "", want, 1, true), "'" .. want .. "' in '" .. tostring(text) .. "'") end
local function led(id, name, more) local g = { leaderName = name } for k, v in pairs(more or {}) do g[k] = v end return G(id, g) end
local TANK, HEAL, DPS = "TANK", "HEALER", "DAMAGER"

T.test("mplus filters: regions narrow at once, and count what they hide", function()
    local _, page = open({ led(1, "A-Stormrage"), led(2, "B-Frostmourne"), led(3, "C-Azralon"), led(4, "D-QuelThalas"), led(5, "E-Aman'Thul"), led(6, false) })
    has(row(page, 2).sub:GetText(), "OCE"); has(row(page, 3).sub:GetText(), "BR"); has(row(page, 4).sub:GetText(), "LAT"); has(row(page, 1).sub:GetText(), "NA")
    local n = LR.Calls("Search")
    click(pick(page, "OCE"))
    T.eq(order(page), "2 5 6", "a leader nobody can read yet stays")
    has(page.head:GetText(), "3"); has(page.head:GetText(), "hidden by your filters"); has(page.filters.text:GetText(), "1")
    click(pick(page, "BR")); T.eq(order(page), "2 3 5 6")
    click(pick(page, "OCE")); click(pick(page, "BR")); T.eq(#page.table.rows, 6, "none lit is every region")
    T.eq(LR.Calls("Search"), n, "no search for a click")
    clean()
end)

T.test("mplus filters: a leader without a realm is from yours", function()
    local _, page = open({ led(1, "A"), led(2, "B-Stormrage") }, nil, function() _G.GetNormalizedRealmName = function() return "Saurfang" end end)
    click(pick(page, "OCE")); T.eq(order(page), "1")
    clean()
end)

T.test("mplus filters: Europe goes by the realm's language, other places have no row", function()
    local R, page = open({ led(1, "A-Blackmoore"), led(2, "B-РевущийФьорд"), led(3, "C-ChantsÉternels"), led(4, "D-TarrenMill"), led(5, "E-Aggra(Português)"), led(6, "F-Pozzodell'Eternità") }, { region = "EU" })
    click(pick(page, "DE")); T.eq(order(page), "1")
    click(pick(page, "RU")); click(pick(page, "FR")); T.eq(order(page), "1 2 3")
    T.eq(R.Filter.Region({ leaderName = "D-TarrenMill" }), "EN"); T.eq(R.Filter.Region({ leaderName = "E-Aggra(Português)" }), "PT")
    T.eq(R.Filter.Region({ leaderName = "F-Pozzodell'Eternità" }), "IT")
    clean()
    R, page = open({ led(1, "A-X") }, { region = "KR" })
    T.eq(R.Filter.Regions(), nil); T.falsy(pick(page, "NA")); T.eq(#page.table.rows, 1)
    clean()
end)

T.test("mplus filters: room for you, and for everyone in your party", function()
    local three = { { TANK, "WARRIOR", "", true }, { DPS, "MAGE" }, { DPS, "MAGE" } }
    local four = { { TANK, "WARRIOR", "", true }, { DPS, "MAGE" }, { DPS, "MAGE" }, { DPS, "ROGUE" } }
    local _, page = open({ G(1, { who = three }), G(2, { who = four }) })
    has(pick(page, "room").text:GetText(), "me")
    click(pick(page, "room")); T.eq(order(page), "1", "a damage dealer needs a damage place")
    click(page.refresh)
    T.eq(FW.Last("Search").args[6].needsDamage, true, "the server is asked for them too")
    T.falsy(FW.state.filter.needsDamage, "but the saved filter stays yours")
    clean()
    local roles = { player = DPS, party1 = DPS }
    _, page = open({ G(1, { who = three }), G(2, { who = { { TANK, "WARRIOR", "", true }, { DPS, "MAGE" } } }) }, { members = 2 },
        function() _G.UnitGroupRolesAssigned = function(u) return roles[u] or "NONE" end end)
    has(pick(page, "room").text:GetText(), "us")
    click(pick(page, "room")); T.eq(order(page), "2", "two of you need two places")
    clean()
end)

T.test("mplus filters: lust, battle rez, no other of your class, tank or healer", function()
    local _, page = open({ G(1, { who = { { TANK, "DRUID", "", true }, { DPS, "MAGE" } } }), G(2, { who = { { DPS, "ROGUE", "", true } } }), G(3, { who = { { HEAL, "EVOKER", "", true } } }),
        G(4, { who = { { TANK, "WARRIOR", "", true } } }) }, nil, function() stub.SetUnits({ player = { name = "Me", class = "WARRIOR", isPlayer = true } }) end)
    click(pick(page, "lust")); T.eq(order(page), "1 3")
    click(pick(page, "rez")); T.eq(order(page), "1")
    click(pick(page, "lust")); T.eq(order(page), "1"); click(pick(page, "rez"))
    click(pick(page, "either")); T.eq(order(page), "1 3 4"); click(pick(page, "either"))
    click(pick(page, "needsMyClass")); T.eq(FW.state.filter.needsMyClass, true); T.eq(order(page), "1 2 3")
    clean()
end)

T.test("mplus filters: a leader who timed this dungeon, and one rated like you", function()
    local function run(ok) return { { mapName = "Altar of Fangs", bestRunLevel = 12, bestLevelIncrement = ok and 1 or 0, finishedSuccess = ok, mapScore = 200 } } end
    local _, page = open({ G(1, { leaderDungeonScoreInfo = run(true), leaderOverallDungeonScore = 2600 }), G(2, { leaderDungeonScoreInfo = run(false), leaderOverallDungeonScore = 3000 }),
        G(3, { leaderOverallDungeonScore = 1000 }), G(4, { act = 3 }) }, { score = 2541 })
    click(pick(page, "timed")); T.eq(order(page), "1 4", "a Heroic has no key to time")
    click(pick(page, "timed")); click(pick(page, "mine")); T.eq(order(page), "1 2")
    click(page.refresh)
    T.eq(FW.Last("Search").args[6].minimumRating, 2541); T.eq(FW.state.filter.minimumRating, 0)
    clean()
end)

T.test("mplus filters: your sign-ups stay, and a group that fills up turns red where it stands", function()
    local _, page = open({ led(1, "A-Stormrage"), led(2, "B-Frostmourne"), led(3, "C-Barthilas") }, { apps = { [1] = { "applied", nil, 200 } } })
    click(pick(page, "OCE")); T.eq(order(page), "1 2 3", "signed up to the first")
    click(pick(page, "room"))
    local g = FW.state.known[2]
    g.who = { { TANK, "WARRIOR", "", true }, { DPS, "MAGE" }, { DPS, "MAGE" }, { DPS, "MAGE" } }
    FW.Update(2, {}); LR.Settle(5); LR.Event("GROUP_ROSTER_UPDATE")
    T.eq(order(page), "1 2 3", "nothing moves under the mouse"); T.truthy(row(page, 2).wash:IsShown())
    FW.Answer(); T.eq(order(page), "1 3", "the next answer leaves it out")
    clean()
end)

T.test("mplus filters: everything hidden says so, and Reset brings it back", function()
    local R, page = open({ led(1, "A-Stormrage") })
    click(pick(page, "BR"))
    T.eq(#page.table.rows, 0); T.truthy(page.note:IsShown()); has(page.note.title:GetText(), "No groups match")
    local n = LR.Calls("Search")
    click(page.note.go); FW.Answer()
    T.eq(LR.Calls("Search"), n + 1); T.eq(order(page), "1"); T.eq(next(R.Filter.Own().regions), nil); T.falsy(page.note:IsShown())
    clean()
end)

T.test("mplus filters: the whole panel in one look, unlit buttons dimmer", function()
    local R, page = open({ led(1, "A-Stormrage") }, { filter = { activities = {}, minimumRating = 1900 } })
    local slider
    for _, p in ipairs(page.panel.body.pieces) do slider = slider or p.slider end
    T.eq(slider.box:GetText(), "1900", "from the first look")
    local real = R.Filter.Dungeons
    R.Filter.Dungeons = function()
        local out = real()
        for i = #out + 1, 8 do out[i] = { id = 900 + i, name = "The Blinding Vale" } end
        return out
    end
    DaylightUI.Lfg.Filters.SaveSet("My keys", R.Filter.BOOK)
    click(pick(page, "NA"))
    local body = page.panel.body
    local room = page:GetHeight() - 40 - 10
    T.truthy(body.y > 300 and body.y <= room, "nothing scrolls: " .. body.y .. " of " .. room)
    local INK = DaylightUI.Style.INK
    T.eq((pick(page, "NA").text:GetTextColor()), INK.VALUE[1]); T.near((select(3, pick(page, "BR").text:GetTextColor())), INK.LABEL[3], 0.01)
    clean()
end)

T.test("mplus filters: a saved set keeps them, an older set has none", function()
    local R, page, DUI = open({ led(1, "A-Stormrage"), led(2, "B-Frostmourne") })
    local Sets, book = DUI.Lfg.Filters, R.Filter.BOOK
    Sets.SaveSet("Old", book); DUI.DB.Root().lfg.keys[1].filters.own = nil
    click(pick(page, "OCE")); click(pick(page, "lust")); click(pick(page, "lust"))
    Sets.SaveSet("Down under", book)
    Sets.ApplySet("Old", book); LR.Settle(5); T.eq(order(page), "1 2")
    Sets.ApplySet("Down under", book); LR.Settle(5); T.eq(order(page), "2"); T.eq(FW.state.filter.own, nil, "the client never sees ours")
    clean()
end)

T.test("mplus filters: the dungeons show your best key, raids keep out of it all", function()
    local R, page = open({ led(1, "A-Stormrage") }, nil, function()
        _G.C_MythicPlus = setmetatable({ GetSeasonBestForMap = function(id) if id == 41 then return { level = 18, dungeonScore = 300 } end end }, { __index = _G.C_MythicPlus })
    end)
    local pics
    for _, p in ipairs(page.panel.body.pieces) do pics = pics or p.pics end
    T.eq(pics[1].best:GetText(), "+18"); T.eq(pics[2].best:GetText() or "", "")
    click(pick(page, "BR")); T.eq(#page.table.rows, 0)
    FW.state.groups = { G(5, { act = 5, leaderName = "A-Stormrage" }) }
    click(R.rail.rows["find:3"]); FW.Answer(); T.eq(order(page), "5")
    clean()
end)
