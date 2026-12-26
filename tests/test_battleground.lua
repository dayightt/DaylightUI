local stub = require("stub")

-- Battleground timers (QoL/Battleground.lua): in Alterac Valley and Arathi
-- Basin two angled halves sum up each side (towers and graveyards, or bases
-- held), a strip of chips drains for each base being taken, Arathi Basin
-- says who wins first, and Shift-click on a chip tells the team.

local AB, AV = 529, 30
local AB_MAP, AV_MAP = 1461, 1459

-- Textures by the retail POI numbers Forever uses: n = neutral, a/h = held,
-- ac/hc = being taken by that side.
local TEX = {
    stables = { a = 38, ac = 37, hc = 39, h = 40, n = 36 },
    lumber = { a = 23, ac = 22, hc = 24, h = 25, n = 21 },
    smith = { a = 28, ac = 27, hc = 29, h = 30, n = 26 },
    mine = { a = 18, ac = 17, hc = 19, h = 20, n = 16 },
    farm = { a = 33, ac = 32, hc = 34, h = 35, n = 31 },
    tower = { a = 11, ac = 9, hc = 12, h = 10 },
    grave = { a = 15, ac = 4, hc = 14, h = 13 },
}

local sent
local function login(before)
    sent = {}
    local DUI = stub.Load({ qol = true, before = function()
        stub.SetUnits({ player = { name = "Daylight", class = "WARRIOR", isPlayer = true, health = 100, maxHealth = 100 } })
        _G.C_ChatInfo = _G.C_ChatInfo or {}
        C_ChatInfo.InChatMessagingLockdown = function() return stub.chatLocked == true end
        -- HasRestrictions: in chat lockdown (a whole battleground) addon code is
        -- refused with ADDON_ACTION_BLOCKED "UNKNOWN()", seen in game; a secure
        -- macro click (the player's own /i) still sends.
        C_ChatInfo.SendChatMessage = function(text, kind)
            if stub.chatLocked and (stub.inSecure or 0) == 0 then
                error("ADDON_ACTION_BLOCKED: SendChatMessage in chat lockdown", 2)
            end
            sent[#sent + 1] = { text = text, kind = kind }
        end
        stub.chatLocked = nil
        if before then before() end
    end })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    return DUI, stub.qol.Battleground
end

local function holder() return _G.DaylightUIBgTimers end
local function DUI_Style() return DaylightUI.Style end

-- What a line says, without its color codes.
local function words(fs) return (stub.Text(fs) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end

-- Arathi Basin, every base at its spot from west to east.
local function enterAB(fields)
    stub.areaPois[AB_MAP] = {}
    local spots = { { 101, "Stables", "stables", 0.40 }, { 102, "Lumber Mill", "lumber", 0.20 },
        { 103, "Blacksmith", "smith", 0.45 }, { 104, "Gold Mine", "mine", 0.70 }, { 105, "Farm", "farm", 0.60 } }
    for _, s in ipairs(spots) do
        local f = (fields or {})[s[3]] or "n"
        stub.SetPoi(AB_MAP, s[1], { name = s[2], textureIndex = TEX[s[3]][f], x = s[4], y = 0.5 }, true)
    end
    stub.SetInstance("pvp")
    stub.instanceID = AB
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
end

local function enterAV()
    stub.areaPois[AV_MAP] = {}
    stub.SetPoi(AV_MAP, 201, { name = "Dun Baldar North Bunker", textureIndex = TEX.tower.a, x = 0.45, y = 0.10 }, true)
    stub.SetPoi(AV_MAP, 202, { name = "Icewing Bunker", textureIndex = TEX.tower.a, x = 0.50, y = 0.30 }, true)
    stub.SetPoi(AV_MAP, 203, { name = "Iceblood Tower", textureIndex = TEX.tower.h, x = 0.48, y = 0.60 }, true)
    stub.SetPoi(AV_MAP, 204, { name = "Stormpike Graveyard", textureIndex = TEX.grave.a, x = 0.42, y = 0.15 }, true)
    stub.SetPoi(AV_MAP, 205, { name = "Iceblood Graveyard", textureIndex = TEX.grave.h, x = 0.52, y = 0.62 }, true)
    stub.SetPoi(AV_MAP, 206, { name = "Snowfall Graveyard", textureIndex = 7, x = 0.55, y = 0.40 }, true)
    stub.SetInstance("pvp")
    stub.instanceID = AV
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
end

local function leave()
    stub.SetInstance(nil)
    stub.instanceID = nil
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
end

local function fight()
    stub.EnterCombat()
    stub.SetRestriction("PvPMatch", true)
end

local function find(Bg, name)
    for _, b in ipairs(Bg.Bases()) do if b.name == name then return b end end
end

local function shownChips()
    local out = {}
    for _, c in ipairs(holder().chips) do if c:IsShown() and c.base then out[#out + 1] = c end end
    table.sort(out, function(a, b) return a.base.x < b.base.x end)
    return out
end

-- What one side's half says.
-- What one side's half says: its two parts (towers and graveyards in Alterac
-- Valley, left part first), or its one in Arathi Basin.
local function side(name)
    local h = holder().sides[name]
    local text = words(h.parts[1].text)
    if h.parts[2].text:IsShown() then text = text .. "  " .. words(h.parts[2].text) end
    return text
end

-- The tooltip lines a hover shows, as "left right" strings.
local function hoverLines(frame)
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local lines = {}
    local add, double = GameTooltip.AddLine, GameTooltip.AddDoubleLine
    local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    GameTooltip.AddLine = function(self, text, ...) lines[#lines + 1] = plain(text) return add(self, text, ...) end
    GameTooltip.AddDoubleLine = function(self, l, r, ...)
        lines[#lines + 1] = plain(l) .. " " .. plain(r)
        return double(self, l, r, ...)
    end
    frame:GetScript("OnEnter")(frame)
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = add, double
    return table.concat(lines, " | ")
end

-- The hover spot of a side's half showing `what` ("towers", "gy" or "bases").
local function spotOf(name, what)
    for _, part in ipairs(holder().sides[name].parts) do
        if part.what == what and part.hit:IsShown() then return part.hit end
    end
end

local function run(secs)
    local n = math.max(1, math.floor(secs * 10 + 0.5))
    for _ = 1, n do
        stub.Advance(secs / n)
        local h = holder()
        if h and h:IsShown() and h:GetScript("OnUpdate") then stub.RunOnUpdate(h, secs / n) end
    end
end

T.test("AB: an assaulted base gets a chip filling over 61 s in the taker's color", function()
    local _, Bg = login()
    enterAB({ lumber = "h" })
    fight()
    T.truthy(holder() and holder():IsShown(), "the timers show in Arathi Basin")
    T.eq(#shownChips(), 0, "no chips while nothing is being taken")
    stub.SetPoi(AB_MAP, 102, { textureIndex = TEX.lumber.ac })
    local b = find(Bg, "Lumber Mill")
    T.eq(b.taker, "Alliance")
    T.near(b.endsAt - GetTime(), 61, 0.01, "Forever's Arathi Basin capture time")
    local chips = shownChips()
    T.eq(#chips, 1)
    T.eq(stub.Text(chips[1].short), "LM")
    T.eq(chips[1].drain.key, "BG_ALLIANCE", "the taker's color")
    T.near(chips[1].drain:GetValue(), 0, 0.01, "empty at the start")
    run(20)
    T.near(chips[1].drain:GetValue(), 20 / 61, 0.01, "it fills up as the capture runs")
    T.eq(Bg.Line(b), "Lumber Mill: Alliance takes it in 0:41")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("AB: the game's own seconds win over the measured time", function()
    local _, Bg = login()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc, secondsLeft = 40 })
    T.near(find(Bg, "Farm").endsAt - GetTime(), 40, 0.01)
end)

T.test("AV: a tower being assaulted gets a chip draining over 301 s", function()
    local _, Bg = login()
    enterAV()
    fight()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    local b = find(Bg, "Icewing Bunker")
    T.eq(b.taker, "Horde")
    T.eq(b.owner, "Alliance", "still the defender's until it falls")
    T.near(b.endsAt - GetTime(), 301, 0.01, "Forever's Alterac Valley capture time")
    T.eq(Bg.Line(b), "Icewing Bunker: Horde takes it in 5:01")
    local chip = b.chip
    T.truthy(chip and chip.drain:IsShown(), "the chip shows its drain line")
    T.eq(chip.drain.key, "BG_HORDE")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("chips carry the short names players use; other names their first letters", function()
    local _, Bg = login()
    enterAV()
    stub.SetPoi(AV_MAP, 205, { textureIndex = TEX.grave.ac })
    T.eq(stub.Text(find(Bg, "Iceblood Graveyard").chip.short), "IB")
    T.eq(Bg.Short("Lumber Mill"), "LM")
    T.eq(Bg.Short("Cimetière de Glace-sang"), "CDG", "a name not listed: its words' first letters")
    T.eq(Bg.Short("Écurie"), "É", "letters outside plain English stay whole")
    T.isnil(find(Bg, "Snowfall Graveyard").owner, "an unknown icon is nobody's")
end)

T.test("strip show together; the strip holds only bases being taken, in map order", function()
    local _, Bg = login()
    enterAB({ stables = "a", smith = "h" })
    local order = {}
    for _, b in ipairs(Bg.Bases()) do order[#order + 1] = b.name end
    T.deq(order, { "Lumber Mill", "Stables", "Blacksmith", "Farm", "Gold Mine" }, "west to east")
    T.eq(#shownChips(), 0, "no chip for a base nobody is taking")
    stub.SetPoi(AB_MAP, 104, { textureIndex = TEX.mine.ac })
    stub.SetPoi(AB_MAP, 101, { textureIndex = TEX.stables.hc })
    local chips = shownChips()
    T.eq(#chips, 2, "a chip for each base being taken")
    T.eq(stub.Text(chips[1].short), "ST")
    T.eq(stub.Text(chips[2].short), "GM")
    local chip = find(Bg, "Stables").chip
    T.eq(chip.icon:GetAlpha(), 1, "the icon, in full, says what the base is")
    T.eq(chip.icon:GetTexture(), Bg.ICON_ART, "Daylight UI's own icons, not the game's map art")
    T.eq(chip.kind, "stables")
    T.near(select(1, chip.icon:GetTexCoord()), Bg.ICON_CELL.stables / 8, 0.0001, "the stables' cell")
    local r, g, b = chip.icon:GetVertexColor()
    T.deq({ r, g, b }, { DaylightUI.Style.INK.TEXT[1], DaylightUI.Style.INK.TEXT[2], DaylightUI.Style.INK.TEXT[3] },
        "soft white, so the shape always reads")
    T.truthy(chip.floor:IsShown(), "the holder's glow on the floor")
    T.eq(chip.floor.key, "BG_ALLIANCE")
    local mine = find(Bg, "Gold Mine").chip
    T.eq(mine.kind, "mine")
    T.falsy(mine.floor:IsShown(), "nobody's base: no glow")
    T.truthy(chip:GetWidth() > chip:GetHeight() * 1.3, "wider than tall, so the drain line reads")
    local point, rel, relPoint = chip.short:GetPoint(1)
    T.eq(point, "TOP", "the short name sits under the chip, not over the icon")
    T.eq(rel, chip)
    T.eq(relPoint, "BOTTOM")
    T.eq(find(Bg, "Stables").chip.drain.key, "BG_HORDE", "and drains in the taker's")
    stub.SetPoi(AB_MAP, 101, { textureIndex = TEX.stables.h })
    T.eq(#shownChips(), 1, "a base that fell leaves the strip")
end)

T.test("Alliance caps grow left from the middle, Horde caps right; the soonest sits in the middle", function()
    local _, Bg = login()
    enterAB()
    stub.SetPoi(AB_MAP, 101, { textureIndex = TEX.stables.ac })
    run(10)
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.ac })
    stub.SetPoi(AB_MAP, 103, { textureIndex = TEX.smith.hc })
    local function spot(name)
        local c = find(Bg, name).chip
        local point, _, relPoint, x = c:GetPoint(1)
        return point, relPoint, x
    end
    local p, rp, x = spot("Stables")
    T.eq(p, "TOPRIGHT"); T.eq(rp, "TOP")
    T.eq(x, -Bg.GAP / 2, "the Alliance cap closest to falling is right of the middle's left side")
    local _, _, x2 = spot("Farm")
    T.eq(x2, -Bg.GAP / 2 - (Bg.CHIP_W + Bg.GAP), "the newer one further left")
    local hp, hrp, hx = spot("Blacksmith")
    T.eq(hp, "TOPLEFT"); T.eq(hrp, "TOP")
    T.eq(hx, Bg.GAP / 2, "Horde caps start just right of the middle")
end)

T.test("no timer bars: the halves and the strip carry it all", function()
    local _, Bg = login()
    enterAB()
    stub.SetPoi(AB_MAP, 101, { textureIndex = TEX.stables.ac })
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    T.isnil(holder().bars, "no list of bars")
    local tall = 0
    for _, c in ipairs(shownChips()) do tall = math.max(tall, c:GetHeight()) end
    local names = Bg.NAME_GAP + 10
    T.truthy(holder():GetHeight() <= Bg.SIDE_H + Bg.GAP + tall + names + Bg.GAP, "one line of halves and one of chips")
end)

T.test("AV: each side's half counts its standing towers and its graveyards", function()
    local _, Bg = login()
    enterAV()
    fight()
    T.truthy(holder().sides.Alliance:IsShown() and holder().sides.Horde:IsShown())
    T.eq(side("Alliance"), "2/4 towers  1 GY")
    T.eq(side("Horde"), "1 GY  1/4 towers", "mirrored on the Horde side")
    -- A bunker under attack still stands; an assaulted graveyard is still its holder's.
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    stub.SetPoi(AV_MAP, 205, { textureIndex = TEX.grave.ac })
    T.eq(side("Alliance"), "2/4 towers  1 GY")
    T.eq(side("Horde"), "1 GY  1/4 towers")
    -- The bunker burns down to rubble (an icon that is nobody's); the graveyard falls.
    stub.SetPoi(AV_MAP, 202, { textureIndex = 6 })
    stub.SetPoi(AV_MAP, 205, { textureIndex = TEX.grave.a })
    T.eq(side("Alliance"), "1/4 towers  2 GY")
    T.eq(side("Horde"), "0 GY  1/4 towers")
    -- The Alliance assault a Horde tower: still the Horde's while it stands.
    stub.SetPoi(AV_MAP, 203, { textureIndex = TEX.tower.ac })
    T.eq(side("Horde"), "0 GY  1/4 towers")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the halves leave room around their words and a clean seam between them", function()
    local _, Bg = login()
    enterAV()
    local a, h = holder().sides.Alliance, holder().sides.Horde
    T.truthy(Bg.SIDE_CUT - Bg.SIDE_OVERLAP >= 3, "the slants never touch")
    -- Both cuts lean the same way, side by side: mirrored ends opened a V between them.
    local sa, sh = DUI_Style().GetSlant(a), DUI_Style().GetSlant(h)
    T.eq(sa.side, "right"); T.isnil(sa.under)
    T.eq(sh.side, "left"); T.eq(sh.under, "left", "the Horde end's bottom sticks out, parallel to the Alliance's")
    T.truthy(Bg.SIDE_W >= 240, "wide enough for '4/4 towers  3 GY' with padding")
    T.eq(stub.Text(a.parts[1].text):find("|c", 1, true) ~= nil, true, "words dimmer than numbers")
    T.truthy(a:IsShown() and h:IsShown())
end)

T.test("hover a side's towers or graveyards to see which ones they are", function()
    login()
    enterAV()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    local gy = hoverLines(spotOf("Alliance", "gy"))
    T.truthy(gy:find("Stormpike Graveyard"), "the Alliance's graveyard")
    T.falsy(gy:find("Iceblood Graveyard"), "not the Horde's")
    local towers = hoverLines(spotOf("Alliance", "towers"))
    T.truthy(towers:find("Dun Baldar North Bunker Standing"))
    T.truthy(towers:find("Icewing Bunker Under attack 5:01"), "a tower being taken, with its time")
    T.falsy(towers:find("Iceblood Tower"), "the Horde's tower is on the other half")
    stub.SetPoi(AV_MAP, 202, { textureIndex = 6 })
    towers = hoverLines(spotOf("Alliance", "towers"))
    T.truthy(towers:find("Icewing Bunker Destroyed"), "a burned tower stays listed as destroyed")
    T.truthy(hoverLines(spotOf("Horde", "gy")):find("Iceblood Graveyard Held"))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Every tooltip line written while `fn` runs, as "left right" strings.
local function linesDuring(fn)
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local lines = {}
    local add, double = GameTooltip.AddLine, GameTooltip.AddDoubleLine
    local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    GameTooltip.AddLine = function(self, text, ...) lines[#lines + 1] = plain(text) return add(self, text, ...) end
    GameTooltip.AddDoubleLine = function(self, l, r, ...)
        lines[#lines + 1] = plain(l) .. " " .. plain(r)
        return double(self, l, r, ...)
    end
    fn()
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = add, double
    return table.concat(lines, " | ")
end

T.test("a hovered tooltip counts down while the mouse stays on it", function()
    local _, Bg = login()
    enterAV()
    fight()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    local chip = find(Bg, "Icewing Bunker").chip
    T.truthy(hoverLines(chip):find("Horde takes it in 5:01"))
    local later = linesDuring(function() run(3) end)
    T.truthy(later:find("Horde takes it in 4:58"), "the chip's tooltip ticks: " .. later)
    chip:GetScript("OnLeave")(chip)
    T.eq(linesDuring(function() run(2) end), "", "nothing redrawn once the mouse leaves")
    local spot = spotOf("Alliance", "towers")
    T.truthy(hoverLines(spot):find("Icewing Bunker Under attack 4:56"))
    later = linesDuring(function() run(3) end)
    T.truthy(later:find("Icewing Bunker Under attack 4:53"), "the side's tooltip ticks too: " .. later)
    spot:GetScript("OnLeave")(spot)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("Arathi: hover a side's half to see its bases", function()
    login()
    enterAB({ stables = "a", lumber = "a", smith = "h" })
    stub.SetPoi(AB_MAP, 102, { textureIndex = TEX.lumber.hc })
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.ac })
    local lines = hoverLines(spotOf("Alliance", "bases"))
    T.truthy(lines:find("Stables Held"))
    T.truthy(lines:find("Lumber Mill Under attack 1:01"))
    T.truthy(lines:find("Farm Taking it 1:01"))
    T.falsy(lines:find("Blacksmith"))
end)

T.test("AB: each side's half counts the bases it holds", function()
    login()
    enterAB({ stables = "a", lumber = "a", smith = "h" })
    T.eq(side("Alliance"), "2 bases")
    T.eq(side("Horde"), "1 base", "one base, said as one")
    stub.SetPoi(AB_MAP, 101, { textureIndex = TEX.stables.hc })
    T.eq(side("Alliance"), "1 base", "a base under assault scores for nobody")
    T.eq(holder().sides.Alliance.key, "BG_ALLIANCE")
    T.eq(holder().sides.Horde.key, "BG_HORDE")
end)

T.test("two flips at once, one retaken: old chip gone, new one restarted in the new taker's color", function()
    local _, Bg = login()
    enterAB()
    fight()
    stub.SetPoi(AB_MAP, 101, { textureIndex = TEX.stables.ac }, true)
    stub.SetPoi(AB_MAP, 103, { textureIndex = TEX.smith.hc }, true)
    stub.FireEvent("AREA_POIS_UPDATED")
    T.eq(#shownChips(), 2, "both flips in one update")
    run(30)
    -- The Stables fall to the Alliance; the Horde take back the Blacksmith's assault.
    stub.SetPoi(AB_MAP, 101, { textureIndex = TEX.stables.a }, true)
    stub.SetPoi(AB_MAP, 103, { textureIndex = TEX.smith.ac }, true)
    stub.FireEvent("AREA_POIS_UPDATED")
    run(0.5)
    local chips = shownChips()
    T.eq(#chips, 1, "the fallen base's chip leaves")
    T.eq(stub.Text(chips[1].short), "BS")
    T.eq(chips[1].drain.key, "BG_ALLIANCE", "the new taker's color")
    T.near(find(Bg, "Blacksmith").endsAt - GetTime(), 61, 0.6, "a fresh countdown")
    T.eq(find(Bg, "Stables").owner, "Alliance")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("leaving clears the strip; AB after AV starts clean", function()
    local _, Bg = login()
    enterAV()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    leave()
    run(1)
    T.falsy(holder():IsShown(), "gone outside a battleground")
    T.eq(#Bg.Bases(), 0)
    enterAB()
    T.eq(#Bg.Bases(), 5, "only Arathi's bases")
    T.eq(#shownChips(), 0, "no chip carried over")
    T.isnil(find(Bg, "Icewing Bunker"))
end)

T.test("nothing runs outside a battleground, and the driver stops with nothing counting", function()
    login()
    run(1)
    local h = holder()
    T.truthy(h == nil or not h:IsShown(), "nothing shown in the open world")
    enterAB()
    T.isnil(holder():GetScript("OnUpdate"), "no driver while no base is being taken")
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.ac })
    T.truthy(holder():GetScript("OnUpdate"), "a driver while one is")
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.a })
    run(1)
    T.isnil(holder():GetScript("OnUpdate"), "and none after")
end)

T.test("a base whose timer just ran out waits at 0:00 for the map, then counts again if it never falls", function()
    local _, Bg = login()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.ac })
    run(61 + Bg.LATE - 2)
    stub.RunTickers()
    local chips = shownChips()
    T.eq(#chips, 1)
    T.eq(chips[1].drain:GetValue(), 1, "full once its time is up")
    T.eq(Bg.Line(find(Bg, "Farm")), "Farm: Alliance takes it in 0:00", "a moment's wait for the map")
    T.isnil(holder():GetScript("OnUpdate"), "nothing left to count")
    run(3)
    stub.RunTickers()
    T.eq(Bg.Line(find(Bg, "Farm")), "Farm: Alliance takes it in 1:01", "still being taken: the count starts over")
    T.truthy(holder():GetScript("OnUpdate"), "and runs again")
    T.near(shownChips()[1].drain:GetValue(), 0, 0.01, "its line empty again")
end)

-- Ticket: a bunker assaulted, defended and assaulted again sat at "takes it
-- in 0:00". When the defence and the new assault fall between two reads of
-- the map, the icon looks unchanged and the old count ran out early.
T.test("AV: a bunker defended and assaulted again unseen doesn't sit at 0:00", function()
    local _, Bg = login()
    enterAV()
    fight()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    run(120)
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.a }, true)    -- defended, no read
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc }, true)   -- assaulted again, no read
    run(181 + Bg.LATE + 1)
    stub.RunTickers()
    local b = find(Bg, "Icewing Bunker")
    T.eq(b.taker, "Horde")
    T.near(b.endsAt - GetTime(), 301, 0.01, "counts again from the full time")
    T.truthy(holder():GetScript("OnUpdate"), "the chip counts again")
    T.eq(#shownChips(), 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Game seconds left over from the first assault would end the second count
-- early; it starts over once the base plainly didn't fall.
T.test("AV: leftover game seconds on a second assault don't leave it at 0:00", function()
    local _, Bg = login()
    enterAV()
    stub.SetPoi(AV_MAP, 205, { textureIndex = TEX.grave.ac })
    run(200)
    stub.SetPoi(AV_MAP, 205, { textureIndex = TEX.grave.h })
    T.eq(#shownChips(), 0, "defended: the chip leaves")
    stub.SetPoi(AV_MAP, 205, { textureIndex = TEX.grave.ac, secondsLeft = 30 })
    T.near(find(Bg, "Iceblood Graveyard").endsAt - GetTime(), 30, 0.01)
    stub.SetPoi(AV_MAP, 205, { secondsLeft = 0 }, true)
    run(30 + Bg.LATE + 1)
    stub.RunTickers()
    T.near(find(Bg, "Iceblood Graveyard").endsAt - GetTime(), 301, 0.01, "counts again")
end)

-- Every turn of a base changing hands, both sides: assaulted, defended (gone),
-- assaulted again (a fresh count), taken (gone).
T.test("AV and AB: assault, defence, assault again and capture each start or clear the count", function()
    local _, Bg = login()
    enterAV()
    local cases = {
        { 202, "Icewing Bunker", TEX.tower, "a", "hc", "Horde" },
        { 203, "Iceblood Tower", TEX.tower, "h", "ac", "Alliance" },
        { 204, "Stormpike Graveyard", TEX.grave, "a", "hc", "Horde" },
        { 205, "Iceblood Graveyard", TEX.grave, "h", "ac", "Alliance" },
    }
    for _, k in ipairs(cases) do
        local id, name, tex, held, taking, taker = k[1], k[2], k[3], k[4], k[5], k[6]
        stub.SetPoi(AV_MAP, id, { textureIndex = tex[taking] })
        run(100)
        stub.SetPoi(AV_MAP, id, { textureIndex = tex[held] })
        T.isnil(find(Bg, name).taker, name .. ": defended, no count")
        run(5)
        stub.SetPoi(AV_MAP, id, { textureIndex = tex[taking] })
        T.eq(find(Bg, name).taker, taker)
        T.near(find(Bg, name).endsAt - GetTime(), 301, 0.01, name .. ": a fresh count")
        run(301)
        local won = taker == "Horde" and tex.h or tex.a
        stub.SetPoi(AV_MAP, id, { textureIndex = tex == TEX.tower and 6 or won })
        T.isnil(find(Bg, name).taker, name .. ": taken, no count")
    end
    T.eq(#shownChips(), 0)
    leave()
    enterAB({ farm = "h" })
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.ac })
    run(30)
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.h })
    T.eq(#shownChips(), 0, "AB: defended")
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.ac })
    T.near(find(Bg, "Farm").endsAt - GetTime(), 61, 0.01, "AB: a fresh count")
    run(61)
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.a })
    T.eq(#shownChips(), 0, "AB: taken")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game in Alterac Valley: bases sat at 0:00 after they had fallen,
-- because the map's change came without an AREA_POIS_UPDATED.
T.test("a base that falls without the map's event still leaves the strip", function()
    local _, Bg = login()
    enterAV()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    stub.SetPoi(AV_MAP, 204, { textureIndex = TEX.grave.hc })
    T.eq(#shownChips(), 2)
    run(310)
    stub.SetPoi(AV_MAP, 202, { textureIndex = 6 }, true)            -- burned, no event
    stub.SetPoi(AV_MAP, 204, { textureIndex = TEX.grave.h }, true)  -- Horde's now, no event
    stub.RunTickers()
    T.eq(#shownChips(), 0, "both chips gone once the map is read again")
    T.eq(find(Bg, "Stormpike Graveyard").owner, "Horde")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a base retaken without the map's event stops counting", function()
    local _, Bg = login()
    enterAB({ farm = "h" })
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.ac })
    run(10)
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.h }, true)   -- defended, no event
    stub.RunTickers()
    T.isnil(find(Bg, "Farm").taker)
    T.eq(#shownChips(), 0)
end)

T.test("nothing re-reads the map while no base is being taken", function()
    login()
    enterAB({ farm = "ac" })
    run(1)
    local live = 0
    for _, t in ipairs(stub.tickers) do if not t.cancelled then live = live + 1 end end
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.a })
    local after = 0
    for _, t in ipairs(stub.tickers) do if not t.cancelled then after = after + 1 end end
    T.eq(after, live - 1, "the re-read stops once nothing is being taken")
    leave()
end)

T.test("AB: win line names the side that gets there first, with its time", function()
    local _, Bg = login()
    enterAB({ stables = "a", lumber = "a", mine = "a", smith = "h", farm = "h" })
    stub.widgets[7467] = { leftBarMax = 2000, leftBarValue = 1200, rightBarValue = 900 }
    stub.FireEvent("UPDATE_UI_WIDGET", { widgetID = 7467 })
    local side, secs = Bg.Win()
    T.eq(side, "Alliance")
    -- 800 points to go at 10/6 a second (3 bases) = 480 s; the Horde need 1100 at 10/9.
    T.near(secs, 480, 0.5)
    T.eq(words(holder().win), "Alliance wins in 8:00")
    run(10)
    T.eq(words(holder().win), "Alliance wins in 7:50", "counts down between score updates")
end)

T.test("no win line in AV; a tie or an unreadable score shows none", function()
    local _, Bg = login()
    enterAB({ stables = "a", farm = "h" })
    stub.widgets[7467] = { leftBarMax = 2000, leftBarValue = 500, rightBarValue = 500 }
    stub.FireEvent("UPDATE_UI_WIDGET", { widgetID = 7467 })
    T.isnil(Bg.Win(), "a tie")
    T.falsy(holder().win:IsShown())
    stub.widgets[7467] = nil
    stub.FireEvent("UPDATE_UI_WIDGET", { widgetID = 7467 })
    T.isnil(Bg.Win(), "nothing to read")
    enterAV()
    T.isnil(Bg.Win(), "Alterac has none")
    T.falsy(holder().win:IsShown())
end)

-- In a battleground chat lockdown holds the whole time, and addon code can't
-- send then. The click goes through a secure /i macro button laid over the
-- chip while Shift is held, as the player's own macro would.
local function sayButton() return _G.DaylightUIBgSay end
local function shiftOver(chip)
    stub.shift = true
    chip:GetScript("OnEnter")(chip)
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
end

T.test("Shift-click on a base tells the team in instance chat", function()
    local _, Bg = login(function() stub.secure = true end)
    enterAB({ lumber = "h" })
    stub.chatLocked = true
    stub.SetPoi(AB_MAP, 102, { textureIndex = TEX.lumber.ac })
    run(19)
    local chip = shownChips()[1]
    chip:GetScript("OnEnter")(chip)
    T.falsy(sayButton() and sayButton():IsShown(), "no Shift, the chip keeps its own mouse")
    shiftOver(chip)
    local b = sayButton()
    T.truthy(b and b:IsShown(), "Shift over a chip lays the button on it")
    stub.SecureClick(b, "LeftButton", false)
    T.eq(#sent, 1)
    T.eq(sent[1].kind, "INSTANCE_CHAT")
    T.eq(sent[1].text, "Lumber Mill: Alliance takes it in 0:42")
    stub.SecureClick(b, "LeftButton", false)
    T.eq(#sent, 1, "not twice within a few seconds")
    run(6)
    stub.SecureClick(b, "LeftButton", false)
    T.eq(sent[2].text, "Lumber Mill: Alliance takes it in 0:36", "again once the gap has passed")
    stub.shift = false
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
    T.falsy(b:IsShown(), "letting go of Shift takes it away")
    T.eq(Bg.Line(find(Bg, "Blacksmith")), "Blacksmith: nobody holds it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a chip's tooltip names the base and its time, with no Shift-click note", function()
    login()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local lines = {}
    local add, double = GameTooltip.AddLine, GameTooltip.AddDoubleLine
    GameTooltip.AddLine = function(self, text, ...) lines[#lines + 1] = tostring(text) return add(self, text, ...) end
    GameTooltip.AddDoubleLine = function(self, l, r, ...)
        lines[#lines + 1] = tostring(l) .. " " .. tostring(r)
        return double(self, l, r, ...)
    end
    local chip = shownChips()[1]
    chip:GetScript("OnEnter")(chip)
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = add, double
    local all = table.concat(lines, " | ")
    T.falsy(all:find("Shift%-click"), "the feature stays, the note doesn't")
    T.truthy(all:find("Farm"))
end)

-- The player's error: the chip's own click sent from addon code and was blocked.
T.test("Shift-click on the chip itself never sends from addon code", function()
    login()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    stub.chatLocked = true
    stub.shift = true
    local chip = shownChips()[1]
    chip:GetScript("OnMouseUp")(chip, "LeftButton")
    stub.shift = false
    T.eq(#sent, 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A fight's lockdown keeps the secure button off (moving it would lock the
-- strip in place), so Shift-click then says how to share it.
T.test("in a fight Shift-click puts nothing protected over the chip and says why", function()
    local DUI = login(function() stub.secure = true end)
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    stub.chatLocked = true
    local chip = shownChips()[1]
    shiftOver(chip)
    T.truthy(sayButton():IsShown())
    fight()
    T.falsy(sayButton():IsShown(), "off the chip before the lockdown")
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    chip:GetScript("OnEnter")(chip)
    T.falsy(sayButton():IsShown(), "not laid on in a fight")
    local said = {}
    local showError = DUI.ShowError
    DUI.ShowError = function(text) said[#said + 1] = text end
    chip:GetScript("OnMouseUp")(chip, "LeftButton")
    DUI.ShowError = showError
    T.eq(#sent, 0)
    T.eq(#said, 1, "the player learns why nothing went out")
    stub.shift = false
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Players' reports from Alterac Valley: the line went into their open chat box and
-- Enter was refused ("ADDON_ACTION_BLOCKED UNKNOWN()"), since a line an addon wrote
-- in never goes out in a chat lockdown. The /i macro still does.
T.test("in chat lockdown Shift-click tells the team with the chat box open, and leaves the box alone", function()
    login(function() stub.secure = true end)
    local chat = stub.GameChat()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    stub.chatLocked = true
    chat.Open()
    chat.Type("inc farm")
    local chip = shownChips()[1]
    shiftOver(chip)
    stub.SecureClick(sayButton(), "LeftButton", false)
    stub.shift = false
    T.eq(chat.box:GetText(), "inc farm", "nothing written in the game's box")
    T.eq(#sent, 1, "the line went out on its own")
    T.eq(sent[1].kind, "INSTANCE_CHAT")
    T.truthy(sent[1].text:find("^Farm: Horde takes it in %d:%d%d$"), sent[1].text)
    chat.Enter()
    T.deq(chat.blocked, {}, "the player's own line isn't refused")
    T.deq(chat.sent, { "inc farm" })
    chat.done()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("in a fight in chat lockdown the open chat box is left alone and the player told what works", function()
    local DUI = login(function() stub.secure = true end)
    local chat = stub.GameChat()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    stub.chatLocked = true
    chat.Open()
    chat.Type("inc farm")
    local chip = shownChips()[1]
    fight()
    local said, showError = {}, DUI.ShowError
    DUI.ShowError = function(text) said[#said + 1] = text end
    stub.shift = true
    chip:GetScript("OnMouseUp")(chip, "LeftButton")
    stub.shift = false
    DUI.ShowError = showError
    T.eq(chat.box:GetText(), "inc farm", "nothing written in the game's box")
    T.eq(#sent, 0)
    T.deq(said, { DUI.L["Shift-click it after the fight to tell your team."] }, "one line, and it's true here")
    chat.Enter()
    T.deq(chat.blocked, {}, "the player's own line isn't refused")
    T.deq(chat.sent, { "inc farm" })
    chat.done()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("with no chat lockdown an open chat box takes the line, in a fight too", function()
    login(function() stub.secure = true end)
    local chat = stub.GameChat()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    chat.Open()
    local chip = shownChips()[1]
    shiftOver(chip)
    stub.SecureClick(sayButton(), "LeftButton", false)
    local text = chat.box:GetText()
    T.eq(#sent, 0, "the player sends it with Enter")
    T.truthy(text:find("^Farm: Horde takes it in %d:%d%d$"), text)
    chat.box:SetText("")
    fight()
    chip:GetScript("OnMouseUp")(chip, "LeftButton")
    T.truthy(chat.box:GetText():find("^Farm: Horde takes it in"), chat.box:GetText())
    stub.shift = false
    chat.Enter()
    T.deq(chat.blocked, {})
    T.eq(#chat.sent, 1)
    chat.done()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("only a left Shift-click tells the team", function()
    login(function() stub.secure = true end)
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    local chip = shownChips()[1]
    shiftOver(chip)
    T.eq(sayButton():GetAttribute("type"), "macro")
    T.eq(table.concat(sayButton().__clicks or {}, ","), "LeftButtonUp", "left clicks only")
    chip:GetScript("OnMouseUp")(chip, "RightButton")
    stub.shift = false
    T.eq(#sent, 0)
end)

T.test("switched off: nothing in a battleground", function()
    local DUI = login()
    DUI:Set("QoL", "bgTimers", false)
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    local h = holder()
    T.truthy(h == nil or not h:IsShown())
    DUI:Set("QoL", "bgTimers", true)
    T.truthy(holder():IsShown(), "on again shows it at once")
end)

-- A profile from before the timers shipped: the last release's saved data with
-- the step that turns them off for existing profiles not done yet (the
-- snapshot was taken on the release that brought them, so it has it done).
local function fromBefore()
    local Check = require("release_check")
    local data = require("release_data")
    local saved = data.saved
    local was = {}
    for name, p in pairs(saved.profileData or {}) do
        if type(p) == "table" then was[name] = p.bgTimersOff1; p.bgTimersOff1 = nil end
    end
    local DUI = Check.Load(saved) -- loads a copy
    for name, v in pairs(was) do saved.profileData[name].bgTimersOff1 = v end
    -- The release loader says "never in an instance"; a battleground is one.
    _G.IsInInstance = function() local k = stub.instance or "none"; return k ~= "none", k end
    return DUI
end

T.test("existing profile: off, asked once on first AV/AB entry; no keeps it off; never asked twice", function()
    local DUI = fromBefore()
    T.eq(DUI:Get("QoL", "bgTimers"), false, "a profile from before starts with it off")
    T.eq(DUI:Get("QoL", "bgTimersAsk"), true)
    T.eq(stub.AskText(), "", "not asked in the open world")
    enterAB()
    stub.RunTimers()
    T.truthy(stub.AskText():find("battleground"), "asked on the first entry")
    DUI.Widgets.CloseAsk()
    T.eq(DUI:Get("QoL", "bgTimers"), false, "closing it keeps it off")
    T.isnil(DUI:Get("QoL", "bgTimersAsk"))
    leave()
    enterAV()
    stub.RunTimers()
    T.eq(stub.AskText(), "", "never asked twice, and nothing else is asked in there")
    local h = holder()
    T.truthy(h == nil or not h:IsShown())
end)

T.test("existing profile: yes turns it on and shows the strip at once", function()
    local DUI = fromBefore()
    enterAB()
    stub.RunTimers()
    DUI.Widgets.Answer(true)
    T.eq(DUI:Get("QoL", "bgTimers"), true)
    T.truthy(holder() and holder():IsShown(), "the strip shows straight away")
end)

T.test("existing profile: not asked in a fight, asked once it ends", function()
    local DUI = fromBefore()
    stub.EnterCombat()
    enterAB()
    stub.RunTimers()
    T.eq(stub.AskText(), "", "waits for the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(stub.AskText():find("battleground"))
    T.truthy(DUI)
end)

T.test("new profile: on, never asked", function()
    local DUI = login()
    T.eq(DUI:Get("QoL", "bgTimers"), true)
    enterAB()
    stub.RunTimers()
    T.eq(stub.AskText(), "")
    T.eq(DaylightUIDB.profileData[DUI.DB.activeName].bgTimersOff1, true)
end)

T.test("test mode shows the Arathi sample", function()
    local DUI = login()
    DUI.SetTestMode(true)
    T.truthy(holder() and holder():IsShown(), "the sample shows in test mode")
    T.eq(#shownChips(), 2, "with two bases being taken")
    T.eq(side("Alliance"), "2 bases")
    DUI.SetTestMode(false)
    T.falsy(holder():IsShown())
end)

-- A /reload starts a new session: the clock the game counts from starts again,
-- the wall clock goes on. reload() keeps the saved data and moves the wall
-- clock on by `gone` seconds, as if the loading screen took that long.
local function reload(gone)
    local saved = DaylightUIDB
    local inside, id, wall = stub.instance, stub.instanceID, time()
    -- Still inside the battleground while the UI loads, its map not yet read.
    local _, Bg = login(function()
        DaylightUIDB = saved
        stub.SetInstance(inside)
        stub.instanceID = id
        stub.SetTime(wall)   -- the clock on the wall goes on across a /reload
    end)
    stub.Advance(gone or 0)
    return Bg
end

T.test("a /reload in the middle of a capture keeps its time", function()
    login()
    enterAB()
    stub.SetPoi(AB_MAP, 102, { textureIndex = TEX.lumber.ac })
    run(30)
    local Bg = reload(2)
    enterAB({ lumber = "ac" })
    local b = find(Bg, "Lumber Mill")
    T.near(b.endsAt - GetTime(), 29, 1.01, "the same capture, 30 s in plus the loading screen")
    T.eq(Bg.Line(b), "Lumber Mill: Alliance takes it in 0:29")
end)

T.test("a capture saved in another match, or one already over, is not used", function()
    login()
    enterAB()
    stub.SetPoi(AB_MAP, 105, { textureIndex = TEX.farm.hc })
    run(10)
    leave()
    local Bg = reload(5)
    enterAB({ farm = "hc" })
    T.near(find(Bg, "Farm").endsAt - GetTime(), 61, 0.01, "left the match: a new count")
    run(10)
    Bg = reload(120)
    enterAB({ farm = "hc" })
    T.near(find(Bg, "Farm").endsAt - GetTime(), 61, 0.01, "the saved one ran out long ago")
    run(5)
    Bg = reload(1)
    enterAB({ farm = "ac" })
    T.near(find(Bg, "Farm").endsAt - GetTime(), 61, 0.01, "the other side is taking it now")
end)

-- ---------------------------------------------------------------------
-- The start countdown
-- ---------------------------------------------------------------------

-- The game's own countdown frame, as TimerTracker keeps it.
local function gameTimer()
    local t = CreateFrame("Frame")
    t.type = Enum.StartTimerType.PvPBeginTimer
    t.isFree = false
    _G.TimerTracker = { timerList = { t } }
    return t
end

local function startIn(secs)
    stub.FireEvent("START_TIMER", Enum.StartTimerType.PvPBeginTimer, secs, 120)
end

local function countFrame() return _G.DaylightUIBgCount end

-- Runs the countdown's own driver along with the clock.
local function runCount(secs)
    local n = math.max(1, math.floor(secs * 20 + 0.5))
    for _ = 1, n do
        stub.Advance(secs / n)
        local c = countFrame()
        -- The game runs OnUpdate only on a visible frame.
        if c and c:IsVisible() and c:GetScript("OnUpdate") then stub.RunOnUpdate(c, secs / n) end
        local k = _G.DaylightUIBgClock
        if k and k:IsVisible() and k:GetScript("OnUpdate") then stub.RunOnUpdate(k, secs / n) end
        local h = holder()
        if h and h:IsShown() and h:GetScript("OnUpdate") then stub.RunOnUpdate(h, secs / n) end
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, secs / n) end
    end
end

T.test("start: the game's countdown hides behind a bar, then big numbers, then a burst", function()
    login()
    enterAV()
    local t = gameTimer()
    startIn(30)
    T.eq(t:GetAlpha(), 0, "the game's own countdown is veiled, its sounds kept")
    T.truthy(holder().start and holder().start:IsShown(), "a bar while more than 10 s are left")
    runCount(5)
    T.eq(tostring(stub.Text(holder().start.time)), "0:25", "the bar counts down")
    runCount(15.2)
    T.truthy(countFrame():IsShown(), "big numbers from 10")
    T.eq(tostring(stub.Text(countFrame().num)), "10")
    runCount(9.3)
    T.eq(tostring(stub.Text(countFrame().num)), "1")
    runCount(0.6)
    T.truthy(countFrame().ring:IsShown(), "the 1 bursts as it goes")
    runCount(1)
    T.falsy(countFrame():IsShown())
    T.eq(t:GetAlpha(), 1, "the game's frame is given back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("start: the last number's burst stays on screen, the game's logo stays hidden", function()
    login()
    enterAV()
    local t = gameTimer()
    -- At zero the game frees its countdown and plays its faction logo for 1.2 s.
    local goPlaying = false
    t.GoTextureAnim = { IsPlaying = function() return goPlaying end }
    startIn(12)
    runCount(12.02)
    goPlaying, t.isFree = true, true
    T.truthy(countFrame().ring:IsShown(), "the 1 bursts")
    runCount(0.15)
    T.truthy(countFrame().host:GetAlpha() > 0.8, "the 1 is still clearly there 0.15 s into its burst")
    runCount(0.4)
    T.truthy(countFrame():IsShown(), "the burst is still playing at 0.55 s")
    runCount(0.5)
    T.falsy(countFrame():IsShown(), "the burst is over")
    T.eq(t:GetAlpha(), 0, "the game's logo is never shown halfway through its own animation")
    stub.RunTimersOnce()
    T.eq(t:GetAlpha(), 0, "still hidden while the logo plays")
    goPlaying = false
    stub.RunTimersOnce()
    T.eq(t:GetAlpha(), 1, "the game's frame is given back once its animation ends")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("start: a zone change after the countdown starts keeps it veiled", function()
    login()
    enterAV()
    local t = gameTimer()
    startIn(110)
    -- The game frees its countdown only on a loading screen, so a zone
    -- change arriving after START_TIMER leaves its bar running.
    stub.FireEvent("ZONE_CHANGED_NEW_AREA")
    runCount(1)
    T.eq(t:GetAlpha(), 0, "the game's countdown stays veiled")
    T.truthy(holder().start and holder().start:IsShown(), "Daylight UI's bar keeps counting")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- Options
-- ---------------------------------------------------------------------

T.test("options: each piece switches off on its own", function()
    local DUI = login()
    enterAB({ stables = "a", farm = "h" })
    stub.widgets[7467] = { leftBarMax = 2000, leftBarValue = 1200, rightBarValue = 900 }
    stub.FireEvent("UPDATE_UI_WIDGET", { widgetID = 7467 })
    stub.SetPoi(AB_MAP, 102, { textureIndex = TEX.lumber.ac })
    T.truthy(holder().win:IsShown() and holder().sides.Alliance:IsShown() and #shownChips() == 1)
    DUI:Set("QoL", "bgWin", false)
    T.falsy(holder().win:IsShown(), "win line off")
    DUI:Set("QoL", "bgSides", false)
    T.falsy(holder().sides.Alliance:IsShown() or holder().sides.Horde:IsShown(), "halves off")
    DUI:Set("QoL", "bgChips", false)
    T.eq(#shownChips(), 0, "chips off")
    run(1)
    T.isnil(holder():GetScript("OnUpdate"), "nothing left to count with every piece off")
    DUI:Set("QoL", "bgChips", true)
    T.eq(#shownChips(), 1, "back at once")
end)

T.test("options: start countdown off leaves the game's own", function()
    local DUI = login()
    DUI:Set("QoL", "bgStart", false)
    enterAV()
    local t = gameTimer()
    startIn(30)
    runCount(25)
    T.eq(t:GetAlpha(), 1, "the game's countdown shows")
    T.truthy(countFrame() == nil or not countFrame():IsShown())
    T.truthy(holder().start == nil or not holder().start:IsShown())
end)

T.test("options: countdown burst off just fades the last number", function()
    local DUI = login()
    DUI:Set("QoL", "bgBurst", false)
    enterAV()
    gameTimer()
    startIn(12)
    runCount(11.1)
    runCount(0.5)
    T.falsy(countFrame().ring:IsShown(), "no ring")
    T.falsy(countFrame().glow:IsShown(), "no glow")
    runCount(1)
    T.falsy(countFrame():IsShown(), "and it's gone")
end)

T.test("options: chips show only the drain line, or their seconds too", function()
    local DUI, Bg = login()
    enterAB()
    stub.SetPoi(AB_MAP, 102, { textureIndex = TEX.lumber.ac })
    run(20)
    local chip = shownChips()[1]
    T.falsy(chip.secs:IsShown(), "off by default")
    DUI:Set("QoL", "bgChipSeconds", true)
    run(0.1)
    T.truthy(chip.secs:IsShown())
    T.eq(words(chip.secs), "0:41")
    DUI:Set("QoL", "bgChipSeconds", false)
    T.falsy(chip.secs:IsShown())
    T.truthy(Bg)
end)

T.test("options: sizes of the halves, chips, text and countdown", function()
    local DUI, Bg = login()
    enterAV()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    DUI:Set("QoL", "bgSideWidth", 300)
    DUI:Set("QoL", "bgSideHeight", 30)
    DUI:Set("QoL", "bgChipWidth", 60)
    DUI:Set("QoL", "bgChipHeight", 40)
    DUI:Set("QoL", "bgTextSize", 15)
    DUI:Set("QoL", "bgChipTextSize", 12)
    local a = holder().sides.Alliance
    T.eq(a:GetWidth(), (300 + Bg.SIDE_OVERLAP) / 2)
    T.eq(a:GetHeight(), 30)
    local chip = shownChips()[1]
    T.eq(chip:GetWidth(), 60)
    T.eq(chip:GetHeight(), 40)
    T.eq(select(2, a.parts[1].text:GetFont()), 15)
    T.eq(select(2, holder().win:GetFont()), 15)
    T.eq(select(2, chip.short:GetFont()), 12)
    T.eq(select(2, chip.secs:GetFont()), 12)
    DUI:Set("QoL", "bgCountSize", 90)
    gameTimer()
    startIn(5)
    T.eq(select(2, countFrame().num:GetFont()), 90)
end)

T.test("options: Size scales the halves and chips with the unlock handle's own", function()
    local DUI, Bg = login()
    enterAB()
    local base = DUI.Movers.Scale(Bg.MOVER)
    DUI:Set("QoL", "bgScale", 1.5)
    T.near(holder():GetScale(), base * 1.5, 0.001)
end)

T.test("options: the halves and chips wear their own borders once off the global style", function()
    local DUI = login()
    enterAV()
    stub.SetPoi(AV_MAP, 202, { textureIndex = TEX.tower.hc })
    stub.RunTimers()
    local chip, half = shownChips()[1], holder().sides.Alliance
    T.truthy(chip and chip.shell and half.shell, "both have a shell")
    local RED = { 0.9, 0.1, 0.1 }
    local function border(s) local r, g, b = s.border.LEFT:GetVertexColor(); return { r, g, b } end
    local before = border(chip.shell)
    DUI:Set("QoL", "bgFrame.global", false)
    stub.RunTimers()
    T.rgb(border(chip.shell), before, "switching off changes nothing by itself")
    DUI:Set("QoL", "bgFrame.borderColor", "custom")
    DUI:Set("QoL", "bgFrame.borderCustom", RED)
    DUI:Set("QoL", "bgFrame.borderPx", 4)
    stub.RunTimers()
    T.rgb(border(chip.shell), RED, "the chip's own color")
    T.rgb(border(half.shell), RED, "the half's own color")
    T.eq(chip.shell.opts.look[2], "bgFrame")
    DUI:Set("QoL", "bgFrame.global", true)
    stub.RunTimers()
    T.rgb(border(chip.shell), before, "back on General's")
end)

T.test("options: the start bar wears the same borders as the halves and chips", function()
    local DUI = login()
    gameTimer()
    enterAV()
    startIn(60)
    stub.RunTimers()
    local bar = holder().start
    T.truthy(bar and bar.shell, "the start bar has a shell")
    local RED = { 0.9, 0.1, 0.1 }
    DUI:Set("QoL", "bgFrame.global", false)
    DUI:Set("QoL", "bgFrame.borderColor", "custom")
    DUI:Set("QoL", "bgFrame.borderCustom", RED)
    stub.RunTimers()
    local r, g, b = bar.shell.border.LEFT:GetVertexColor()
    T.rgb({ r, g, b }, RED, "the start bar's own color")
end)
