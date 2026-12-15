local stub = require("stub")

-- DaylightUI.API 1.29: what a plugin needs to give party and raid frames a
-- whole look of its own while every feature stays Daylight UI's: held styles
-- that leave the saved sizes alone, hidden shells, its own fonts, threat and
-- state for painters, row and line options, the separator and a frame's reach.

local function login(before) return stub.Load({ module = true, before = before }) end

local function settle()
    stub.RunTimers()
    stub.RunTimers()
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

local function member(ns, group, i, unit, fields)
    local h = group.header
    local b = CreateFrame("Button", "DaylightUI" .. (group == ns.Raid and "Raid" or "Party") .. "HeaderUnitButton" .. i, h)
    b:SetAttribute("unit", unit)
    local u = { name = "Lift", isPlayer = true, class = "PRIEST", health = 5, maxHealth = 10, power = 3, maxPower = 10 }
    for k, v in pairs(fields or {}) do u[k] = v end
    stub.units[unit] = u
    h.initialConfigFunction(h, b:GetName())
    settle()
    return b
end

local HELD = { "style", "sizesFor", "height", "powerHeight", "tabHeight", "spacing" }
local function hold(me, key, without)
    local t = { ["party.style"] = key, ["party.sizesFor"] = key, ["party.height"] = 25,
        ["party.powerHeight"] = 4, ["party.tabHeight"] = 13, ["party.spacing"] = 30 }
    if without then t["party." .. without] = nil end
    return me.Override("UnitFrames", t)
end

-- A party whose live heights differ from the ones stored for Daylight, as a
-- profile that was resized by hand has them.
local function resized(DUI)
    DUI:Set("UnitFrames", "party.height", 50)
    DUI:Set("UnitFrames", "party.powerHeight", 10)
    local sizes = copy(DUI:Get("UnitFrames", "party.sizes"))
    sizes.daylight.height, sizes.daylight.powerHeight = 55, 13
    DUI:Set("UnitFrames", "party.sizes", sizes)
    settle()
end

T.test("api reskin: holding a style with its sizes leaves the saved sizes alone", function()
    local DUI, ns = login()
    local me = DUI.API.For("Pinline")
    T.truthy(me.AddFrameStyle("party", { label = "Pinline", row = true, line = true, sizes = { party = { height = 25 } } }))
    resized(DUI)
    local before = copy(DUI:Get("UnitFrames", "party"))
    local h = hold(me, "Pinline:party")
    T.truthy(h, "held")
    settle()
    T.eq(DUI:Get("UnitFrames", "party.height"), 25, "the held height shows")
    T.eq(ns.UF.StyleOf(DUI:Get("UnitFrames", "party")), "Pinline:party")
    T.eq(DUI:Get("UnitFrames", "party.sizes").daylight.height, 55, "Daylight's stored height untouched while held")
    DUI.API.Off(h)
    settle()
    T.deq(DUI:Get("UnitFrames", "party"), before, "the party's settings are exactly as they were")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: held and released in a fight, the saved sizes still come back", function()
    local DUI = login()
    local me = DUI.API.For("Pinline")
    me.AddFrameStyle("party", { label = "Pinline", sizes = { party = { height = 25 } } })
    resized(DUI)
    local before = copy(DUI:Get("UnitFrames", "party"))
    stub.EnterCombat()
    local h = hold(me, "Pinline:party")
    settle()
    DUI.API.Off(h)
    settle()
    stub.LeaveCombat()
    settle()
    T.deq(DUI:Get("UnitFrames", "party"), before)
    local h2 = hold(me, "Pinline:party")
    stub.EnterCombat()
    settle()
    stub.LeaveCombat()
    settle()
    DUI.API.Off(h2)
    settle()
    T.deq(DUI:Get("UnitFrames", "party"), before, "also when the fight ends while it is held")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: without sizesFor the heights are stored, as for a style the player picks", function()
    local DUI = login()
    local me = DUI.API.For("Pinline")
    me.AddFrameStyle("party", { label = "Pinline", sizes = { party = { height = 25 } } })
    resized(DUI)
    local h = hold(me, "Pinline:party", "sizesFor")
    settle()
    T.truthy(DUI:Get("UnitFrames", "party.sizes").daylight.height ~= 55, "the heights then live were stored under Daylight")
    DUI.API.Off(h)
    settle()
end)

-- ---------------------------------------------------------------------
-- Claimed shells
-- ---------------------------------------------------------------------

local function claimShell(API, kind, owner)
    return API.For(owner or "Pinline").Paint(kind, function() end, { owns = { "shell", "lineShell" } })
end

T.test("api reskin: the shell and the line's shell are parts", function()
    local DUI, ns = login()
    ns.SetStyle("look.style", "ribbon")
    settle()
    local b = member(ns, ns.Party, 1, "party1")
    local p = DUI.API.Parts(b)
    T.eq(p.shell, DUI.Style.GetShell(b))
    T.truthy(b.line and p.lineShell == DUI.Style.GetShell(b.line), "the power line's own shell")
    local r = member(ns, ns.Raid, 1, "raid1")
    T.eq(DUI.API.Parts(r).shell, DUI.Style.GetShell(r))
    T.isnil(DUI.API.Parts(r).lineShell, "a tile has no line")
end)

T.test("api reskin: a claimed shell stays hidden through layouts, threat and a style change, and the border keeps its size", function()
    local DUI, ns = login()
    local S, UF = DUI.Style, ns.UF
    stub.SetGroup(true, true, 10)
    local b = member(ns, ns.Party, 1, "party1")
    local r = member(ns, ns.Raid, 1, "raid1")
    local px = S.BorderPx(r)
    local _, _, _, hx, hy = r.health:GetPoint(1)
    T.truthy(S.GetShell(b):IsShown() and S.GetShell(r):IsShown(), "Daylight UI's own with no claim")
    local hp, hr = claimShell(DUI.API, "party"), claimShell(DUI.API, "raid")
    settle()
    T.falsy(S.GetShell(b):IsShown(), "the party member's shell is hidden")
    T.falsy(S.GetShell(r):IsShown(), "the tile's too")
    UF.ApplyThreat(r, "aggro"); UF.ApplyThreat(b, "aggro")
    UF.ApplyThreat(r, nil); UF.ApplyThreat(b, nil)
    DUI:Set("UnitFrames", "raid.height", 44)
    local was = DUI:Get("general", "borderPx")
    DUI:Set("general", "borderPx", was + 3)
    settle()
    DUI:Set("general", "borderPx", was)
    settle()
    T.falsy(S.GetShell(b):IsShown(), "still hidden after layouts and threat")
    T.falsy(S.GetShell(r):IsShown())
    T.eq(S.BorderPx(r), px, "the border keeps its thickness")
    local _, _, _, x, y = r.health:GetPoint(1)
    T.eq(x, hx, "so the bar's inset is unchanged"); T.eq(y, hy)
    -- A second plugin asking for the same piece gets the usual one line.
    local before = #stub.chat
    claimShell(DUI.API, "raid", "Other")
    T.truthy(#stub.chat > before, "said in chat")
    DUI.API.Off(hp); DUI.API.Off(hr)
    settle()
    T.truthy(S.GetShell(b):IsShown(), "back with the claim gone")
    T.falsy(S.GetShell(r):IsShown(), "the tile passed to the next plugin that asked")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: a tile dressed in a fight under restrictions has its shell hidden too", function()
    local DUI, ns = login()
    stub.SetGroup(true, true, 10)
    claimShell(DUI.API, "raid")
    settle()
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    local r = member(ns, ns.Raid, 2, "raid2")
    T.falsy(DUI.Style.GetShell(r):IsShown(), "hidden without waiting for the fight to end")
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
    settle()
    T.falsy(DUI.Style.GetShell(r):IsShown())
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- The health text as a part, and fonts a plugin keeps
-- ---------------------------------------------------------------------

local FONT = "Interface/AddOns/Pinline/Asap.ttf"

T.test("api reskin: the health text is the percent part on unit frames, party and raid", function()
    local DUI, ns = login()
    stub.SetGroup(true, true, 10)
    local b, r = member(ns, ns.Party, 1, "party1"), member(ns, ns.Raid, 1, "raid1")
    T.eq(DUI.API.Parts(ns.frames.player).percent, ns.frames.player.percentText)
    T.eq(DUI.API.Parts(b).percent, b.percentText)
    T.eq(DUI.API.Parts(r).percent, r.percentText)
end)

T.test("api reskin: a claimed font survives a layout, a size setting and a font change; Daylight UI still places, shows and fills the text", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "party.showPercent", true)
    local b = member(ns, ns.Party, 1, "party1")
    -- Set once, not at every paint: the hardest case to keep.
    local h = DUI.API.For("Pinline").Paint("party", function() end, { owns = { "nameFont", "percentFont" } })
    settle()
    b.percentText:SetFont(FONT, 14, "THICKOUTLINE")
    b.nameText:SetFont(FONT, 15, "")
    DUI:Set("UnitFrames", "partyText.percent", 20)
    DUI:Set("UnitFrames", "partyText.name", 20)
    DUI:Set("general", "fontScale", 1.3)
    settle()
    local file, size, flags = b.percentText:GetFont()
    T.eq(file, FONT); T.eq(size, 14); T.eq(flags, "THICKOUTLINE")
    file, size = b.nameText:GetFont()
    T.eq(file, FONT, "the name's too"); T.eq(size, 15)
    T.truthy(b.percentText:IsShown(), "still shown by the setting")
    T.truthy(b.percentText:GetPoint(1), "still placed")
    stub.units.party1.health = 7
    stub.FireEvent("UNIT_HEALTH", "party1")
    T.truthy(stub.Text(b.percentText) ~= nil and stub.Text(b.percentText) ~= "", "still filled")
    DUI:Set("UnitFrames", "party.showPercent", false)
    settle()
    T.falsy(b.percentText:IsShown(), "and hidden by it")
    DUI.API.Off(h)
    settle()
    T.truthy((b.nameText:GetFont()) ~= FONT, "Daylight UI's font back on the name at once")
    T.truthy((b.percentText:GetFont()) ~= FONT, "and on the health text")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: a claimed name alone keeps its color only, its font still follows the settings", function()
    local DUI, ns = login()
    local b = member(ns, ns.Party, 1, "party1")
    DUI.API.For("Old").Paint("party", function() end, { owns = { "name" } })
    settle()
    b.nameText:SetFont(FONT, 15, "")
    DUI:Set("general", "fontScale", 1.3)
    settle()
    T.truthy((b.nameText:GetFont()) ~= FONT, "as before 1.29")
end)

T.test("api reskin: a claimed percent keeps the plugin's color, dead or alive", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "party.showPercent", true)
    local b = member(ns, ns.Party, 1, "party1")
    local h = DUI.API.For("Pinline").Paint("party", function(_, parts)
        parts.percent:SetTextColor(0.1, 0.2, 0.3)
    end, { owns = { "percent" } })
    settle()
    local function color() local r, g, bl = b.percentText:GetTextColor(); return { r, g, bl } end
    T.rgb(color(), { 0.1, 0.2, 0.3 })
    ns.UF.PaintPercent(b, 1, 0, 0)
    T.rgb(color(), { 0.1, 0.2, 0.3 }, "a repaint leaves it")
    stub.units.party1.dead = true
    stub.units.party1.health = 0
    stub.FireEvent("UNIT_HEALTH", "party1")
    settle()
    ns.UF.PaintPercent(b, 1, 0, 0)
    T.rgb(color(), { 0.1, 0.2, 0.3 }, "also on a dead member")
    DUI.API.Off(h)
    settle()
    local c = color()
    T.truthy(c[1] ~= 0.1 or c[2] ~= 0.2, "Daylight UI's color back")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- Threat and state for painters
-- ---------------------------------------------------------------------

local function threatLog(API)
    local log = {}
    API.On("FrameThreat", function(kind, frame, unit, level)
        log[#log + 1] = { kind = kind, frame = frame, unit = unit, level = level }
    end, "Pinline")
    return log
end

T.test("api reskin: FrameThreat says when a party member or a raid tile takes and loses aggro, once per change", function()
    local DUI, ns = login()
    stub.SetGroup(true, true, 10)
    local log = threatLog(DUI.API)
    local b = member(ns, ns.Party, 1, "party1")
    local r = member(ns, ns.Raid, 1, "raid1")
    local n = #log
    stub.units.party1.threat = 3
    ns.UF.UpdateThreat(b)
    T.eq(#log, n + 1)
    local e = log[#log]
    T.eq(e.kind, "party"); T.eq(e.frame, b); T.eq(e.unit, "party1"); T.eq(e.level, "aggro")
    ns.UF.UpdateThreat(b)
    ns.UF.ApplyThreat(b, "aggro")
    T.eq(#log, n + 1, "nothing new while it stays")
    stub.units.party1.threat = 0
    ns.UF.UpdateThreat(b)
    T.eq(#log, n + 2); T.isnil(log[#log].level, "nil when it's lost")
    stub.units.raid1.threat = 2
    ns.UF.UpdateThreat(r)
    e = log[#log]
    T.eq(e.kind, "raid"); T.eq(e.frame, r); T.eq(e.level, "aggro")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: FrameThreat follows the frame's Show threat switch, and a late listener hears who has aggro now", function()
    local DUI, ns = login()
    local b = member(ns, ns.Party, 1, "party1", { threat = 3 })
    ns.UF.UpdateThreat(b)
    local log = threatLog(DUI.API)
    T.eq(#log, 1, "told about the aggro already there")
    T.eq(log[1].frame, b); T.eq(log[1].level, "aggro")
    DUI:Set("UnitFrames", "party.showThreat", false)
    settle()
    ns.UF.UpdateThreat(b)
    T.isnil(log[#log].level, "off: no threat is told")
    T.eq(log[#log].frame, b)
end)

T.test("api reskin: FrameThreat is told for test mode's samples, and never carries a secret", function()
    local DUI, ns = login()
    local log = threatLog(DUI.API)
    DUI.SetTestMode(true)
    settle()
    local sample
    for _, e in ipairs(log) do if e.kind == "party" and e.level == "aggro" then sample = e end end
    T.truthy(sample, "the sample tank's aggro")
    DUI.SetTestMode(false)
    settle()
    -- Your target is a boss in an encounter: the numbers are secret there.
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    stub.units.target = { name = "Ragnaros", reaction = 2, health = 50, maxHealth = 100, boss = true,
        threatList = { player = { status = 3, scaled = 100, raw = 100, value = 500 } } }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    settle()
    ns.UF.ApplyThreat(ns.frames.target, nil, stub.Secret(true))
    for _, e in ipairs(log) do
        T.falsy(issecretvalue(e.level), "plain")
        T.truthy(e.level == nil or type(e.level) == "string")
    end
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: with nobody listening a threat change looks nothing up", function()
    local DUI, ns = login()
    local b = member(ns, ns.Party, 1, "party1")
    local R, n = DUI.APIReport, 0
    local kindOf = R.KindOf
    R.KindOf = function(...) n = n + 1; return kindOf(...) end
    for i = 1, 20 do
        stub.units.party1.threat = i % 2 == 0 and 3 or 0
        ns.UF.UpdateThreat(b)
    end
    R.KindOf = kindOf
    T.eq(n, 0)
end)

T.test("api reskin: FrameState says what the frame drew, already inside the paint a change causes", function()
    local DUI, ns = login()
    local API = DUI.API
    local b = member(ns, ns.Party, 1, "party1")
    T.isnil(API.FrameState(b), "alive")
    local seen
    API.For("Pinline").Paint("party", function(frame) if frame == b then seen = API.FrameState(frame) or false end end)
    local u = stub.units.party1
    u.dead, u.health = true, 0
    stub.FireEvent("UNIT_HEALTH", "party1")
    settle()
    T.eq(API.FrameState(b), "dead"); T.eq(seen, "dead", "the painter saw it in the same paint")
    u.ghost = true
    stub.FireEvent("UNIT_HEALTH", "party1")
    settle()
    T.eq(API.FrameState(b), "ghost")
    u.offline = true
    stub.FireEvent("UNIT_CONNECTION", "party1")
    settle()
    T.eq(API.FrameState(b), "offline")
    u.dead, u.ghost, u.offline, u.health = nil, nil, nil, 5
    stub.FireEvent("UNIT_CONNECTION", "party1")
    stub.FireEvent("UNIT_HEALTH", "party1")
    settle()
    T.isnil(API.FrameState(b), "alive again"); T.eq(seen, false)
    T.isnil(API.FrameState(CreateFrame("Frame")), "not one of Daylight UI's frames")
    T.isnil(API.FrameState("party1"))
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- Frame style options: the row, the frames it is for, square line ends
-- ---------------------------------------------------------------------

local function wear(DUI, key)
    DUI.API.For("Pinline").Override("UnitFrames", { ["party.style"] = key, ["party.sizesFor"] = key })
    settle()
end

T.test("api reskin: rowAlways keeps the name row whatever the text settings", function()
    local DUI, ns = login()
    local me = DUI.API.For("Pinline")
    me.AddFrameStyle("plain", { label = "Plain", row = true })
    me.AddFrameStyle("rail", { label = "Rail", row = true, rowAlways = true })
    DUI:Set("UnitFrames", "party.nameOnBar", true)
    DUI:Set("UnitFrames", "party.showPercent", false)
    local b = member(ns, ns.Party, 1, "party1")
    wear(DUI, "Pinline:plain")
    T.eq(b.hitTop, 0, "a row style drops its row with the name on the bar and no number")
    T.isnil(DUI.API.Parts(b).row)
    local up = ns.UF.StyleReach(DUI:Get("UnitFrames", "party"), b)
    T.eq(up, 0)
    DUI:Set("UnitFrames", "party.style", "Pinline:rail")
    DUI:Set("UnitFrames", "party.sizesFor", "Pinline:rail")
    settle()
    T.truthy(b.hitTop > 0, "rowAlways keeps it")
    T.eq(DUI.API.Parts(b).row, b.tab)
    up = ns.UF.StyleReach(DUI:Get("UnitFrames", "party"), b)
    T.eq(up, b.hitTop, "and the room kept for it is the same")
    DUI:Set("UnitFrames", "party.showName", false)
    settle()
    T.truthy(b.hitTop > 0, "also with the name off")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: rowNumber false leaves the health text on the bar", function()
    local DUI, ns = login()
    local me = DUI.API.For("Pinline")
    me.AddFrameStyle("plain", { label = "Plain", row = true })
    me.AddFrameStyle("rail", { label = "Rail", row = true, rowNumber = false })
    DUI:Set("UnitFrames", "party.showPercent", true)
    DUI:Set("UnitFrames", "party.nameOnBar", true)
    local b = member(ns, ns.Party, 1, "party1")
    wear(DUI, "Pinline:plain")
    T.eq(b.percentText:GetParent(), b.tab, "a row style puts the number on its row")
    T.truthy(b.hitTop > 0, "and keeps the row for it")
    DUI:Set("UnitFrames", "party.style", "Pinline:rail")
    DUI:Set("UnitFrames", "party.sizesFor", "Pinline:rail")
    settle()
    T.eq(b.percentText:GetParent(), b.overlay, "on the bar")
    local _, rel = b.percentText:GetPoint(1)
    T.eq(rel, b.health)
    T.eq(b.hitTop, 0, "with nothing left for the row it isn't kept")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

local function styleChoices(DUI, pageId)
    local page = DUI.Options.GetPage(pageId)
    for _, g in ipairs(page and page.groups or {}) do
        for _, it in ipairs(g.items) do
            if it.label == "Frame style" then return (it.choices()), it end
        end
    end
end

T.test("api reskin: a party-only style is in the party's menu only and fills no other frame's sizes", function()
    local DUI, ns = login()
    local me = DUI.API.For("Pinline")
    T.truthy(me.AddFrameStyle("party", { label = "Pinline", desc = "Pinline: the rail.", row = true, line = true,
        frames = { "party", "boat" }, sizes = { party = { height = 25 }, player = { height = 30 } } }))
    settle()
    T.eq(#stub.chat > 0 and string.find(stub.chat[#stub.chat], "boat", 1, true) ~= nil, true, "a frame that takes no style is said")
    local key = "Pinline:party"
    T.truthy(styleChoices(DUI, "UnitFrames.party")[key], "in the party's menu")
    T.isnil(styleChoices(DUI, "UnitFrames.player")[key], "not the player's")
    T.isnil(styleChoices(DUI, "UnitFrames.target")[key])
    local values, row = styleChoices(DUI, "UnitFrames.colors")
    T.isnil(values[key], "not the menu for every frame")
    T.falsy(string.find(row.desc, "the rail", 1, true), "nor in its description")
    T.eq(DUI:Get("UnitFrames", "party.sizes")[key].height, 25, "its heights are kept for the party")
    T.isnil(DUI:Get("UnitFrames", "player.sizes")[key], "and for no other frame")
    T.isnil(DUI:Get("UnitFrames", "target.sizes")[key])
    T.isnil(ns.DEFAULTS.focus.sizes[key])
    -- Set for every frame by hand, the frames it isn't for stay Daylight.
    local height = DUI:Get("UnitFrames", "player.height")
    ns.SetStyle("look.style", key)
    settle()
    T.eq(ns.frames.player.style, "daylight")
    T.eq(DUI:Get("UnitFrames", "player.height"), height, "heights untouched")
    T.eq(ns.UF.StyleOf(DUI:Get("UnitFrames", "party")), "daylight", "the shared pick never gives a style made for some frames")
    ns.SetStyle("party.style", key)
    settle()
    T.eq(ns.UF.StyleOf(DUI:Get("UnitFrames", "party")), key, "the party's own pick does")
    T.eq(DUI:Get("UnitFrames", "party.height"), 25)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: a style without frames is offered everywhere, as before", function()
    local DUI = login()
    DUI.API.For("Slimmy").AddFrameStyle("slim", { label = "Slim", row = true, line = true,
        sizes = { player = { height = 18 } } })
    settle()
    for _, id in ipairs({ "UnitFrames.party", "UnitFrames.player", "UnitFrames.colors" }) do
        T.eq(styleChoices(DUI, id)["Slimmy:slim"], "Slim", id)
    end
    T.eq(DUI:Get("UnitFrames", "player.sizes")["Slimmy:slim"].height, 18)
    T.truthy(DUI:Get("UnitFrames", "party.sizes")["Slimmy:slim"])
end)

T.test("api reskin: lineEnds square gives the power line straight ends on an angled frame", function()
    local DUI, ns = login()
    local me = DUI.API.For("Pinline")
    me.AddFrameStyle("angled", { label = "Angled", line = true })
    me.AddFrameStyle("square", { label = "Square", line = true, lineEnds = "square" })
    local b = member(ns, ns.Party, 1, "party1")
    wear(DUI, "Pinline:angled")
    T.truthy(b.cut and b.cut > 0, "the party frame has an angled end")
    local sl = DUI.Style.GetSlant(b.line)
    T.truthy(sl and sl.side, "a line follows the frame's ends")
    DUI:Set("UnitFrames", "party.style", "Pinline:square")
    DUI:Set("UnitFrames", "party.sizesFor", "Pinline:square")
    settle()
    sl = DUI.Style.GetSlant(b.line)
    T.falsy(sl and sl.side, "square: no angled end on the line")
    T.truthy(b.cut and b.cut > 0, "the frame keeps its own")
    T.truthy(b.line:IsShown() and b.foot > 0)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- The line between the health and an inside power bar
-- ---------------------------------------------------------------------

T.test("api reskin: separatorPx 0 closes the gap over the power bar, unset stays 2 px", function()
    local DUI, ns = login()
    local Pixel = DUI.Pixel
    stub.SetGroup(true, true, 10)
    DUI:Set("UnitFrames", "raid.showPower", true)
    local r = member(ns, ns.Raid, 1, "raid1")
    settle()
    local sep = r.separator
    T.truthy(sep:IsShown(), "a tile with its power bar inside")
    T.eq(DUI:Get("UnitFrames", "raid.separatorPx"), 2, "2 px unless changed")
    T.near(sep:GetHeight(), Pixel.Px(r, 2), 0.001, "as it always was")
    local T0 = Pixel.Px(r, DUI.Style.BorderPx(r))
    local low = ns.UF.OuterHeight(r, setmetatable({ height = 1 }, { __index = DUI:Get("UnitFrames", "raid") }), T0)
    local h = DUI.API.For("Pinline").Override("UnitFrames", "raid.separatorPx", 0)
    settle()
    T.truthy(sep:GetHeight() < 0.01, "no gap")
    T.eq(sep:GetAlpha(), 0, "and nothing drawn for it")
    local _, rel, relPoint = r.health:GetPoint(2)
    T.eq(rel, sep, "the health still ends on it"); T.eq(relPoint, "TOPRIGHT")
    local lower = ns.UF.OuterHeight(r, setmetatable({ height = 1 }, { __index = DUI:Get("UnitFrames", "raid") }), T0)
    T.near(low - lower, Pixel.Px(r, 2), 0.001, "the smallest tile is that much lower")
    DUI.API.Off(h)
    h = DUI.API.For("Pinline").Override("UnitFrames", "raid.separatorPx", 5)
    settle()
    T.near(sep:GetHeight(), Pixel.Px(r, 5), 0.001)
    T.eq(sep:GetAlpha(), 1)
    DUI.API.Off(h)
    settle()
    T.near(sep:GetHeight(), Pixel.Px(r, 2), 0.001, "back to 2 px when released")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- A frame's reach, from its settings
-- ---------------------------------------------------------------------

local function reach(API, f) return { API.FrameReach(f) } end

T.test("api reskin: FrameReach comes from the settings, the same with or without auras, a cast or a pet showing", function()
    local DUI, ns = login()
    local API = DUI.API
    DUI:Set("UnitFrames", "party.auras.debuffs.spot", "above")
    DUI:Set("UnitFrames", "party.auras.debuffs.max", 8)
    DUI:Set("UnitFrames", "party.auras.debuffs.perRow", 4)
    DUI:Set("UnitFrames", "partyPet.enabled", true)
    DUI:Set("UnitFrames", "partyPet.spot", "right")
    DUI:Set("UnitFrames", "partyCastbar.at", "free")
    DUI:Set("UnitFrames", "partyCastbar.spot", "below")
    local b = member(ns, ns.Party, 1, "party1")
    settle()
    local r = reach(API, b)
    T.eq(#r, 4, "up, down, left, right")
    local size = DUI:Get("UnitFrames", "party.auras.debuffs.size")
    T.truthy(r[1] >= 2 * size, "two rows of debuffs above count, shown or not")
    T.truthy(r[4] >= DUI:Get("UnitFrames", "partyPet.width"), "the pet's room on the right, with no pet out")
    T.truthy(r[2] >= DUI:Get("UnitFrames", "partyCastbar.height"), "the cast bar's under it, with no cast")
    -- Now everything shows.
    local debuffs = {}
    for i = 1, 8 do debuffs[i] = { name = "Curse " .. i, icon = 1, spellId = 100 + i, duration = 10, expirationTime = 100 } end
    stub.SetAuras("party1", "HARMFUL", debuffs)
    stub.FireEvent("UNIT_AURA", "party1")
    stub.units.party1.cast = { name = "Flash Heal", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "party1")
    stub.units.partypet1 = { name = "Wolf", health = 5, maxHealth = 10 }
    stub.FireEvent("UNIT_PET", "party1")
    settle()
    T.deq(reach(API, b), r, "nothing moved it")
    -- In a fight under restrictions it only reads, and says the same.
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    T.deq(reach(API, b), r)
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
    settle()
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api reskin: FrameReach grows by exactly what a setting adds", function()
    local DUI, ns = login()
    local API, PC = DUI.API, ns.PartyCasts
    for _, k in ipairs({ "debuffs", "buffs" }) do DUI:Set("UnitFrames", "party.auras." .. k .. ".show", false) end
    DUI:Set("UnitFrames", "partyCastbar.enabled", false)
    local b = member(ns, ns.Party, 1, "party1")
    settle()
    local r = reach(API, b)
    T.eq(r[1], b.tab:IsShown() and b.tabHeight or 0, "only its name tab above")
    T.eq(r[2], 0, "nothing below")
    DUI:Set("UnitFrames", "partyCastbar.enabled", true)
    DUI:Set("UnitFrames", "partyCastbar.at", "free")
    DUI:Set("UnitFrames", "partyCastbar.spot", "below")
    DUI:Set("UnitFrames", "partyCastbar.y", -3)
    settle()
    local r2 = reach(API, b)
    T.near(r2[2], b.casts.own:GetHeight() + PC.GAP + 3, 0.01, "the bar, its gap and its nudge")
    T.eq(r2[1], r[1], "and only that side")
    DUI:Set("UnitFrames", "party.auras.debuffs.show", true)
    DUI:Set("UnitFrames", "party.auras.debuffs.spot", "outright")
    settle()
    local r3 = reach(API, b)
    T.truthy(r3[4] > r2[4], "a group off the right end reaches right")
end)

T.test("api reskin: FrameReach for a raid tile and a unit frame, nil for anything else", function()
    local DUI, ns = login()
    local API = DUI.API
    stub.SetGroup(true, true, 10)
    local t = member(ns, ns.Raid, 1, "raid1")
    settle()
    local r = reach(API, t)
    T.eq(#r, 4)
    for i = 1, 4 do T.truthy(type(r[i]) == "number" and r[i] >= 0) end
    local p = ns.frames.player
    local pr = reach(API, p)
    T.eq(pr[1], p.tab:IsShown() and (p.tabHeight or 0) or 0, "the player's name tab")
    ns.SetStyle("look.style", "ribbon")
    settle()
    pr = reach(API, p)
    T.eq(pr[1], p.hitTop, "Ribbon's row"); T.eq(pr[2], p.foot, "and its power line")
    T.isnil(API.FrameReach(CreateFrame("Frame")))
    T.isnil(API.FrameReach(nil))
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- With no plugin
-- ---------------------------------------------------------------------

T.test("api reskin: with no plugin every shell shows, fonts follow the settings and no setting is written", function()
    local DUI, ns = login()
    stub.SetGroup(true, true, 10)
    local b, r = member(ns, ns.Party, 1, "party1"), member(ns, ns.Raid, 1, "raid1")
    T.truthy(DUI.Style.GetShell(b):IsShown() and DUI.Style.GetShell(r):IsShown())
    local _, size = b.nameText:GetFont()
    DUI:Set("general", "fontScale", 1.3)
    settle()
    local _, bigger = b.nameText:GetFont()
    T.truthy(bigger > size, "the name follows the font size")
    T.eq(b.rowNumber, false, "Daylight has no row"); T.eq(b.lineSquare, false)
    T.eq(DUI:Get("UnitFrames", "raid.separatorPx"), DUI.Style.SEPARATOR_PX)
    T.eq(DUI:Get("UnitFrames", "party.style"), "global", "the style is the player's")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)
