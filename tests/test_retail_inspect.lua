local stub = require("stub")
local CR = require("charworld_retail")

-- Retail: the spec in the character window's header, and the inspect window.

local function hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
local function bare(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function openCharacter(spec, game)
    local world = (game == "forever" and require("charworld") or CR).world(spec)
    local DUI = stub.Load({ character = true, game = game or "retail", before = world })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    DUI:Set("Character", "enabled", true); stub.RunTimers()
    ToggleCharacter("PaperDollFrame"); stub.character.Follow.Tick(); stub.RunTimers()
    return DUI, stub.character
end

T.test("retail header: your spec stands before your class, in the spec's own color", function()
    local DUI, ns = openCharacter({ class = "PALADIN", specIndex = 2 })
    local text = ns.window.sub:GetText()
    T.truthy(bare(text):find("Protection " .. (UnitClass("player")), 1, true), text)
    T.truthy(text:lower():find(hex(DUI.Style.SpecColor(66)) .. "protection", 1, true), text)
end)

T.test("retail header: a spec change while the window is open shows at once", function()
    local _, ns = openCharacter({ class = "PALADIN", specIndex = 2 })
    C_SpecializationInfo.GetSpecialization = function() return 3 end
    stub.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED"); stub.RunTimers()
    T.truthy(bare(ns.window.sub:GetText()):find("Retribution", 1, true), ns.window.sub:GetText())
end)

T.test("retail header: no spec picked yet leaves the class alone", function()
    local _, ns = openCharacter({ class = "PALADIN", specIndex = 2 })
    C_SpecializationInfo.GetSpecialization = function() return nil end
    ns.Window.PaintHeader()
    T.eq(bare(ns.window.sub:GetText()), "Level 60 Human " .. UnitClass("player"))
end)

T.test("forever header: no spec is written", function()
    local _, ns = openCharacter({}, "forever")
    T.falsy(bare(ns.window.sub:GetText()):find("  ", 1, true))
    T.truthy(bare(ns.window.sub:GetText()):find((UnitClass("player")) .. "$"), ns.window.sub:GetText())
end)

-- ---------------------------------------------------------------------
-- The inspect window
-- ---------------------------------------------------------------------
local IW = require("inspectworld")
local RI = require("inspectworld_retail")

local function inspect(spec, page)
    spec = spec or {}
    spec.units = spec.units or RI.UNITS
    local DUI = stub.Load({ game = "retail", before = RI.world(spec) })
    DUI:Set("Inspect", "enabled", true)
    IW.Inspect("target"); RI.Go()
    if page then stub.inspect.Window.Show(page); RI.Go() end
    return DUI, stub.inspect, stub.inspect.Window.frame
end

T.test("retail inspect: the header says their race, spec and class", function()
    local DUI, _, f = inspect({ spec = 251 })
    local text = f.sub:GetText()
    T.truthy(bare(text):find("Frost " .. (UnitClass("target")), 1, true), text)
    T.truthy(text:lower():find(hex(DUI.Style.SpecColor(251)) .. "frost", 1, true), text)
    T.eq(f.guildLink.text:GetText(), "Embers")
end)

T.test("retail inspect: a level the game scales down shows both, one it hides shows ??", function()
    local _, _, f = inspect({ effective = 70 })
    T.truthy(bare(f.sub:GetText()):find("Level 70 (80)", 1, true), f.sub:GetText())
    _, _, f = inspect({ effective = -1 })
    T.truthy(bare(f.sub:GetText()):find("Level ??", 1, true), f.sub:GetText())
end)

T.test("retail inspect: a hidden spec, class and race in a PvP match draw with no error", function()
    local _, ns, f = inspect()
    C_SpecializationInfo.GetInspectSpecialization = function() return stub.Secret(251) end
    stub.SetRestriction("PvPMatch", true)
    stub.FireEvent("INSPECT_READY", UnitGUID("target")); RI.Go()
    ns.Window.Show("talents"); RI.Go()
    T.falsy(bare(tostring(stub.Text(f.sub))):find("Frost", 1, true))
    stub.SetRestriction("PvPMatch", false)
end)

T.test("retail inspect: they level up while shown, and the header follows", function()
    local _, _, f = inspect()
    stub.units.target.level = 81
    stub.FireEvent("UNIT_LEVEL", "target"); RI.Go(5)
    T.truthy(bare(f.sub:GetText()):find("Level 81", 1, true), f.sub:GetText())
end)

T.test("retail inspect: View in Dressing Room tries on their whole look", function()
    local look = { { appearanceID = 7 }, { appearanceID = 9 } }
    local _, _, f = inspect({ look = look })
    local b = f.pages.gear.dress
    T.eq(b.text:GetText(), "View in Dressing Room")
    b:GetScript("OnClick")(b, "LeftButton")
    T.eq(#RI.state.dressed, 1)
    T.eq(RI.state.dressed[1], look)
end)

T.test("retail inspect: a look the client doesn't have yet does nothing", function()
    local _, ns = inspect()
    C_TransmogCollection.GetInspectItemTransmogInfoList = function() end
    ns.GearPage.Dress()
    T.eq(#RI.state.dressed, 0)
end)

T.test("retail inspect: an empty slot's tooltip names the slot", function()
    local _, ns, f = inspect()
    local said
    GameTooltip.SetText = function(_, text) said = text end
    ns.GearPage.Tip(f.pages.gear.slots.Head)
    T.eq(said, HEADSLOT or "Head")
end)

T.test("retail inspect: the wheel zooms the model between the game's limits, a new player starts afar", function()
    local _, ns = inspect()
    local m, seen = ns.Model.model, {}
    m.SetPortraitZoom = function(_, v) seen[#seen + 1] = v end
    for _ = 1, 9 do m:GetScript("OnMouseWheel")(m, 1); RI.Go(8) end
    T.near(m.zoom, 0.7, 0.001)
    T.near(seen[#seen], 0.7, 0.001)
    for _ = 1, 9 do m:GetScript("OnMouseWheel")(m, -1); RI.Go(8) end
    T.near(seen[#seen], 0, 0.001)
    m:GetScript("OnMouseWheel")(m, 1); RI.Go(8)
    ns.Model.SetUnit("target")
    T.eq(seen[#seen], 0)
end)

T.test("retail inspect: someone too far to draw shows their faction's crest, then their model once near", function()
    local _, ns = inspect()
    local m, h = ns.Model.model, ns.Model.holder
    UnitFactionGroup = function() return "Horde", "Horde" end
    m.SetUnit = function() return false end
    ns.Model.SetUnit("target")
    T.truthy(h.crest:IsShown()); T.falsy(m:IsShown())
    m.SetUnit = function() return true end
    ns.Model.SetUnit("target")
    T.falsy(h.crest:IsShown()); T.truthy(m:IsShown())
end)

T.test("retail inspect talents: laid out as the talents window, in three trees, nothing to buy or open", function()
    local _, ns, f = inspect({}, "talents")
    local page = f.pages.talents
    T.eq(#page.trees, 3)
    for _, box in ipairs(page.trees) do T.eq(box.readOnly, true) end
    local w = ns.RetailTalents.Size()
    T.near(f:GetWidth(), w, 1)
    T.isnil(page.trees[2].hero.button:GetScript("OnClick"))
    ns.Window.Show("gear"); RI.Go()
    T.near(f:GetWidth(), ns.Window.W, 1)
end)

T.test("retail inspect talents: the window fits the screen with the stats panel beside it", function()
    local _, _, f = inspect({ stats = true }, "talents")
    T.truthy((f:GetWidth() + f.sideW) * f:GetScale() <= UIParent:GetWidth(), f:GetWidth() .. " + " .. f.sideW)
end)

T.test("retail inspect talents: their loadout's code sits in a box to copy", function()
    local DUI, ns, f = inspect({ code = "CsPABCDEF" }, "talents")
    local asked
    DUI.Widgets.Ask = function(spec) asked = spec end
    f.pages.talents.copy:GetScript("OnClick")(f.pages.talents.copy)
    T.eq(asked.input.initial, "CsPABCDEF")
    T.eq(RI.state.asked[1], "target")
    asked = nil
    C_Traits.GenerateInspectImportString = function() return "" end
    ns.RetailTalents.Copy()
    T.isnil(asked)
end)

T.test("retail inspect talents: search lights the matches and dims the rest", function()
    local _, ns, f = inspect({}, "talents")
    local page = f.pages.talents
    ns.RetailTalents.Search(page, "icebreaker")
    local hit, dim = 0, 0
    for _, box in ipairs(page.trees) do for _, b in ipairs(box.tiles) do
        if b.node and b.hit then hit = hit + 1 elseif b.node and b.dim then dim = dim + 1 end
    end end
    T.eq(hit, 1); T.truthy(dim > 40)
end)

T.test("retail inspect talents: their PvP talents fill the slots, also when they land late", function()
    local pvp = {}
    local _, ns, f = inspect({ pvp = pvp }, "talents")
    local slots = f.pages.talents.pvp.slots
    T.isnil(slots[1].talent)
    pvp[1], pvp[3] = 5434, 5429
    ns.Window.Refill()
    T.eq(slots[1].talent.name, "Bitter Chill"); T.isnil(slots[2].talent); T.eq(slots[3].talent.id, 5429)
end)

T.test("retail inspect stats: ratings and their own main stat, nothing converted", function()
    local CW = require("charworld")
    local _, ns = inspect({ stats = true, gear = { target = { [1] = CW.item("Helm", { quality = 4, level = 259, stats = {
        ITEM_MOD_STRENGTH_SHORT = 400, ITEM_MOD_INTELLECT_SHORT = 400, ITEM_MOD_STAMINA_SHORT = 900,
        ITEM_MOD_CRIT_RATING_SHORT = 210, ITEM_MOD_VERSATILITY = 80 } }) } } })
    ns.Stats.cache = {}
    local t = ns.Stats.Read("target").totals
    T.eq(t.ITEM_MOD_STRENGTH_SHORT, 400); T.isnil(t.ITEM_MOD_INTELLECT_SHORT)
    T.eq(t.ITEM_MOD_CRIT_RATING_SHORT, 210); T.eq(t.ITEM_MOD_VERSATILITY, 80)
    T.isnil(t.ITEM_MOD_ATTACK_POWER_SHORT); T.isnil(t.HEALTH)
    T.eq(ns.Stats.GroupOf("ITEM_MOD_MASTERY_RATING_SHORT"), "enhancements")
end)

local RATINGS = { ["2v2"] = { 1842, 99, 61 }, ["3v3"] = { 2016, 165, 94 }, shuffle = { 2105, 348, 188 }, blitz = { 1650, 41, 22 } }

T.test("retail inspect pvp: a card a bracket, the best rating first, with wins and losses", function()
    local _, _, f = inspect({ ratings = RATINGS, kills = 18204, honor = 127 }, "pvp")
    local page = f.pages.pvp
    local ids = {}
    for i, c in ipairs(page.cards) do ids[i] = c.bracket.id end
    T.eq(table.concat(ids, " "), "shuffle 3v3 2v2 blitz rbg")
    local function y(i) return (select(5, page.cards[i]:GetPoint(1))) end
    T.near(y(1), y(2), 0.01, "the first row is level")
    T.near(y(3), y(5), 0.01, "so is the second")
    T.eq(bare(page.cards[1].record:GetText()), "188 won · 160 lost")
    T.eq(page.cards[1].share:GetText(), "54% won")
    T.truthy(page.cards[5].none:IsShown()); T.falsy(page.cards[5].bar:IsShown())
    T.truthy(page.honorNum:GetText():find("127", 1, true)); T.truthy(page.killsNum:GetText():find("204", 1, true))
end)

T.test("retail inspect pvp: the numbers land after the page is open", function()
    local late = {}
    local _, _, f = inspect({ ratings = late }, "pvp")
    T.truthy(f.pages.pvp.cards[1].none:IsShown())
    late["2v2"] = { 1500, 10, 5 }
    stub.FireEvent("INSPECT_HONOR_UPDATE"); RI.Go()
    T.eq(f.pages.pvp.cards[1].bracket.id, "2v2"); T.falsy(f.pages.pvp.cards[1].none:IsShown())
end)

T.test("retail inspect pvp: too low for ratings shows only the kills, as the game does", function()
    local _, _, f = inspect({ low = true, kills = 12 }, "pvp")
    local page = f.pages.pvp
    T.truthy(page.killsNum:IsShown()); T.falsy(page.honor:IsShown())
    T.falsy(page.cards[1]:IsShown()); T.falsy(page.talents:IsShown())
end)

T.test("retail inspect pvp: no data yet, or hidden numbers, draw with no error", function()
    local _, ns, f = inspect({}, "pvp")
    GetInspectHonorData = function() end
    GetInspectArenaData = function() return stub.Secret(1800), stub.Secret(10), stub.Secret(4) end
    C_PaperDollInfo.GetInspectRatedBGData = function() end
    ns.PvpPage.Fill(f.pages.pvp)
    T.truthy(f.pages.pvp.cards[1].none:IsShown())
end)

T.test("retail inspect guild: its name opens a card, a click beside it or Escape closes it", function()
    local DUI, ns, f = inspect()
    local Card = ns.GuildCard
    local function click() f.guildLink:GetScript("OnClick")(f.guildLink, "LeftButton"); RI.Go() end
    click()
    local rows = Card.view.card.rows
    T.truthy(Card.view:IsShown())
    T.eq(rows[1].value:GetText(), "Area 52"); T.eq(rows[2].value:GetText(), "Horde"); T.eq(rows[3].value:GetText(), "412")
    Card.view:GetScript("OnClick")(Card.view); RI.Go()
    T.falsy(Card.view:IsShown())
    click(); T.truthy(Card.view:IsShown())
    Card.view.keys:GetScript("OnKeyDown")(Card.view.keys, "ESCAPE"); RI.Go()
    T.falsy(Card.view:IsShown()); T.truthy(DUI.Win.IsOpen(f))
end)

T.test("retail inspect guild: another player's guild, or none, closes the card", function()
    local _, ns, f = inspect()
    ns.GuildCard.Open(); RI.Go()
    stub.units.target.guild = nil
    ns.Window.Refill(); RI.Go()
    T.falsy(f.guildLink:IsShown()); T.falsy(ns.GuildCard.view:IsShown())
    stub.units.target.guild = "Other"
    ns.Window.Refill(); RI.Go()
    T.truthy(f.guildLink:IsShown()); T.falsy(ns.GuildCard.IsOpen())
end)

T.test("retail inspect guild: closing the window with the card open, the next open has none", function()
    local _, ns = inspect()
    ns.GuildCard.Open(); RI.Go()
    IW.Hide(); RI.Go()
    IW.Inspect("target"); RI.Go()
    T.falsy(ns.GuildCard.view:IsShown()); T.falsy(ns.GuildCard.IsOpen())
    ns.GuildCard.Open(); T.truthy(ns.GuildCard.view:IsShown())
end)

T.test("retail inspect: the right stick turns and zooms the model only while this window has the controller", function()
    local DUI, ns, f = inspect()
    local m = ns.Model.model
    C_GamePad = { GetDeviceMappedState = function() return { buttons = {}, sticks = { { x = 1, y = 1 }, { x = 0.5, y = 1 } } } end }
    local before = m.facing or 0
    ns.Model.Stick(nil, 0.1)
    T.eq(m.facing or 0, before)
    DUI.Pad.focused = f
    ns.Model.Stick(nil, 0.1)
    T.near(m.facing - before, 0.5 * math.pi * 0.1, 0.001); T.near(m.zoom, 0.045, 0.001)
    DUI.Pad.focused = nil
end)
