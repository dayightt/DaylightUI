local stub = require("stub")

-- In a raid of 10 as its leader (or assist, or neither).
local function login(rank, opts)
    opts = opts or {}
    return stub.Load({ module = true, before = function()
        stub.units.player = { name = "Me", class = "PRIEST", isPlayer = true,
                              leader = rank == "leader", assist = rank == "assist" }
        stub.SetGroup(rank ~= "alone", opts.party ~= true, opts.party and 5 or 10)
    end })
end

local function sweep(L)
    local d = L.driver
    for _ = 1, 40 do
        local f = d:GetScript("OnUpdate")
        if not f then return end
        f(d, 0.02)
    end
end

T.test("leader drawer: only the leader and a raid's assists get the tab", function()
    local _, ns = login("leader")
    T.truthy(ns.Leader.tab:IsShown(), "the leader")
    T.falsy(ns.Leader.card:IsShown(), "closed to start with")
    _, ns = login("assist")
    T.truthy(ns.Leader.tab and ns.Leader.tab:IsShown(), "an assist")
    _, ns = login("member")
    T.falsy(ns.Leader.tab and ns.Leader.tab:IsShown(), "a member gets nothing")
    _, ns = login("alone")
    T.falsy(ns.Leader.tab and ns.Leader.tab:IsShown(), "alone: nothing")
end)

T.test("leader drawer: in a party, for the leader", function()
    local _, ns = login("leader", { party = true })
    T.truthy(ns.Leader.tab:IsShown())
    _, ns = login("assist", { party = true })
    T.falsy(ns.Leader.tab and ns.Leader.tab:IsShown(), "a party has no assists")
end)

T.test("leader drawer: the tab hugs the screen's left edge, the card opens toward the middle", function()
    local DUI, ns = login("leader")
    local L = ns.Leader
    local p, rel, rp, x = L.tab:GetPoint(1)
    T.eq(p, "LEFT"); T.eq(rel, UIParent); T.eq(rp, "LEFT"); T.eq(x, 0)
    T.eq(L.Side(L.tab), "right")
    local cp, crel, crp = L.card:GetPoint(1)
    T.eq(crel, L.tab)
    T.truthy(cp:find("LEFT$") and crp:find("RIGHT$"), "the card on the tab's right")
    T.truthy(DUI.Movers.Get(L.MOVER), "it has an unlock handle")
end)

T.test("leader drawer: Shift-drag moves the tab and keeps the spot; a plain drag or a fight doesn't", function()
    local DUI, ns = login("leader")
    local L, tab = ns.Leader, ns.Leader.tab
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local start, stop = tab:GetScript("OnDragStart"), tab:GetScript("OnDragStop")
    _G.IsShiftKeyDown = function() return false end
    start(tab)
    T.falsy(tab.__moving, "no Shift: no move")
    _G.IsShiftKeyDown = function() return true end
    stub.EnterCombat()
    start(tab)
    T.falsy(tab.__moving, "not in a fight")
    stub.LeaveCombat()
    start(tab)
    T.truthy(tab.__moving, "Shift: it moves")
    -- Where the cursor carried it (the fake game lays nothing out).
    local r = tab:GetEffectiveScale() / UIParent:GetEffectiveScale()
    tab.__center = { (UIParent:GetWidth() / 2 + 200) / r, (UIParent:GetHeight() / 2 + 100) / r }
    stop(tab)
    _G.IsShiftKeyDown = nil
    T.falsy(tab.__moving)
    local saved = DUI.DB.Positions()[L.MOVER]
    T.truthy(saved, "the spot is kept")
    T.near(saved[1], 200, 1); T.near(saved[2], 100, 1)
    T.eq(L.Side(tab), "left", "right of the middle: the card opens left")
    local _, crel, crp = L.card:GetPoint(1)
    T.eq(crel, tab)
    T.truthy(crp:find("LEFT$"), "and hangs off its left")
    DUI:Set("UnitFrames", "leader.opens", "right")
    stub.RunTimers()
    T.eq(L.Side(tab), "right", "picked: it opens right wherever the tab is")
    _, crel, crp = L.card:GetPoint(1)
    T.truthy(crp:find("RIGHT$"), "and hangs off its right")
    DUI:Set("UnitFrames", "leader.opens", "auto")
    stub.RunTimers()
    T.eq(L.Side(tab), "left", "back to the middle of the screen")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("leader drawer: switched off, the tab fades away; back on, it fades in", function()
    local DUI, ns = login("leader")
    DUI:Set("UnitFrames", "leader.enabled", false)
    T.truthy(ns.Leader.tab.leaving, "fading away")
    stub.RunTimers()
    T.falsy(ns.Leader.tab:IsShown())
    DUI:Set("UnitFrames", "leader.enabled", true)
    T.truthy(ns.Leader.tab:IsShown())
end)

T.test("leader drawer: a click sweeps the card open, a second closes it", function()
    local _, ns = login("leader")
    local L = ns.Leader
    L.tab:Click()
    T.truthy(L.card:IsShown())
    T.truthy(L.driver:GetScript("OnUpdate"), "it sweeps")
    sweep(L)
    T.near(L.card:GetWidth(), L.WIDTH, 0.5, "open all the way")
    L.tab:Click()
    sweep(L)
    T.falsy(L.card:IsShown(), "closed")
end)

T.test("leader drawer: the chevron eases it slim and back, never in a fight", function()
    local DUI, ns = login("leader")
    local L = ns.Leader
    L.Open()
    sweep(L)
    local full = L.card:GetHeight()
    local ready = L.readySection
    T.eq(ready.title:GetAlpha(), 1, "full: titles show")
    L.slimButton:Click()
    stub.RunTimers()
    T.truthy(DUI:Get("UnitFrames", "leader.slim"), "the click saves it")
    local function settle()
        for _ = 1, 40 do
            if L.morpher then stub.RunOnUpdate(L.morpher, 0.02) end
        end
    end
    settle()
    local slim = L.card:GetHeight()
    T.truthy(slim < full * 0.7, "much shorter: " .. slim .. " vs " .. full)
    T.eq(ready.title:GetAlpha(), 0, "no titles")
    local x = select(4, L.readyButtons[2].button:GetPoint(1))
    T.truthy(L.readyButtons[2].button:GetWidth() + x <= ready:GetWidth() - L.SLIM_BUTTON + L.SLIM_INSET,
        "the ready row leaves the chevron room")
    stub.EnterCombat()
    L.slimButton:Click()
    stub.RunTimers()
    T.truthy(DUI:Get("UnitFrames", "leader.slim"), "a fight leaves it alone")
    stub.LeaveCombat()
    L.slimButton:Click()
    stub.RunTimers()
    settle()
    T.near(L.card:GetHeight(), full, 0.5, "full again")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("leader drawer: the buttons call the game's ready check, role check and countdown", function()
    local _, ns = login("leader")
    local L = ns.Leader
    L.Open()
    stub.groupCalls = {}
    L.readyButtons[1].button:Click()
    L.readyButtons[2].button:Click()
    L.pullButtons[2].button:Click()
    L.pullButtons[#L.pullButtons].button:Click()
    T.eq(table.concat(stub.groupCalls, " "), "DoReadyCheck() InitiateRolePoll() DoCountdown(10) DoCountdown(0)")
    T.eq(L.sent.seconds, 0, "the last one we sent")
end)

T.test("leader drawer: markers are secure buttons with our icons, skull first", function()
    local DUI, ns = login("leader")
    local t1, w1 = _G.DaylightUILeaderTarget1, _G.DaylightUILeaderWorld1
    T.eq(t1:GetAttribute("macrotext"), "/tm 8", "skull first")
    T.eq(t1.icon:GetTexture(), DUI.MEDIA .. "marker-8.png")
    T.eq(_G.DaylightUILeaderTargetClear:GetAttribute("macrotext"), "/tm 0")
    T.eq(w1:GetAttribute("type"), "worldmarker")
    T.eq(w1:GetAttribute("marker"), 8)
    T.eq(w1:GetAttribute("action1"), "set")
    T.eq(w1:GetAttribute("action2"), "clear", "right-click takes it away")
    T.eq(_G.DaylightUILeaderWorld2:GetAttribute("marker"), 4, "the game's order: cross next")
    T.eq(_G.DaylightUILeaderWorld2.icon:GetTexture(), DUI.MEDIA .. "marker-7.png", "wearing the cross")
    T.eq(_G.DaylightUILeaderWorld3.icon:GetTexture(), DUI.MEDIA .. "marker-6.png", "world 1 is the square")
    T.eq(_G.DaylightUILeaderWorldClear:GetAttribute("action"), "clear")
    T.isnil(_G.DaylightUILeaderWorldClear:GetAttribute("marker"), "every world marker")
    T.truthy(t1:IsProtected())
end)

T.test("leader drawer: in a fight the game's calls dim, the markers stay open", function()
    local _, ns = login("leader")
    local L = ns.Leader
    L.Open()
    sweep(L)
    stub.EnterCombat()
    T.truthy(L.readyButtons[1].button.off, "ready check dims")
    T.truthy(L.pullButtons[1].button.off, "pull dims")
    T.truthy(L.card:IsShown(), "stays open")
    stub.LeaveCombat()
    T.falsy(L.readyButtons[1].button.off)
end)

T.test("leader drawer: in a dungeon or raid the game's calls work between fights, not in chat lockdown", function()
    local _, ns = login("leader")
    local L = ns.Leader
    local before = rawget(_G, "C_ChatInfo")
    _G.C_ChatInfo = { InChatMessagingLockdown = function()
        return stub.restrictions[Enum.AddOnRestrictionType.Chat] == true
    end }
    L.Open()
    sweep(L)
    local ready, pull = L.readyButtons[1].button, L.pullButtons[2].button
    -- Zoning in: the map's restriction holds in and out of fights.
    stub.SetRestriction("Map", true)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.falsy(ready.off, "ready check stays on")
    T.falsy(pull.off, "pull stays on")
    stub.groupCalls = {}
    ready:Click()
    pull:Click()
    T.eq(table.concat(stub.groupCalls, " "), "DoReadyCheck() DoCountdown(10)")
    -- A trash pull, then its end.
    stub.EnterCombat()
    T.truthy(ready.off and pull.off, "a fight dims them")
    stub.LeaveCombat()
    stub.RunTimers()
    T.falsy(ready.off or pull.off, "back after it")
    -- A boss fight goes on after you died in it.
    stub.SetRestriction("Chat", true)
    stub.RunTimers()
    T.truthy(ready.off and pull.off, "chat lockdown dims them")
    stub.SetRestriction("Chat", false)
    stub.RunTimers()
    T.falsy(ready.off or pull.off, "back once it lifts")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
    stub.SetRestriction("Map", false)
    _G.C_ChatInfo = before
end)

T.test("leader drawer: the tab opens and closes it in a fight, the markers ready at once", function()
    local _, ns = login("leader")
    local L = ns.Leader
    L.Open()
    sweep(L)
    L.Close()
    sweep(L)
    T.falsy(L.card:IsShown(), "closed before the fight")
    stub.EnterCombat()
    L.tab:Click()
    T.truthy(L.open, "open")
    T.truthy(L.card:IsShown())
    T.eq(L.card:GetWidth(), L.WIDTH, "its full width: nothing can sweep in a fight")
    T.eq(L.card:GetAlpha(), 1)
    T.truthy(_G.DaylightUILeaderTarget1:IsVisible(), "markers to click")
    T.eq(_G.DaylightUILeaderTarget1:GetParent():GetAlpha(), 1, "the rows are in place")
    L.tab:Click()
    T.falsy(L.open, "closed")
    T.falsy(L.card:IsShown())
    L.tab:Click()
    stub.LeaveCombat()
    T.truthy(L.open, "still open after the fight")
    L.tab:Click()
    sweep(L)
    T.falsy(L.card:IsShown(), "out of combat it sweeps closed as ever")
end)

T.test("leader drawer: never opened before the fight, it still opens whole", function()
    local _, ns = login("leader")
    local L = ns.Leader
    stub.EnterCombat()
    L.tab:Click()
    T.truthy(L.card:IsShown())
    T.eq(L.card:GetWidth(), L.WIDTH)
    T.truthy(_G.DaylightUILeaderWorld1:IsVisible())
    stub.LeaveCombat()
end)

T.test("leader drawer: opened by hand and closed in a fight, the tab goes after it", function()
    local DUI, ns = login("member", { party = true })
    DUI:Set("general", "motion", false)
    DUI.RunCommand("leader")
    local L = ns.Leader
    stub.EnterCombat()
    L.tab:Click()
    T.falsy(L.open)
    T.truthy(L.tab:IsShown(), "protected: it waits")
    stub.LeaveCombat()
    stub.RunTimers()
    T.falsy(L.tab:IsShown(), "gone once the fight ends")
end)

T.test("leader drawer: a fight starting mid-sweep finishes it at once", function()
    local _, ns = login("leader")
    local L = ns.Leader
    stub.secure = true
    L.Open()
    L.driver:GetScript("OnUpdate")(L.driver, 0.02)
    stub.EnterCombat()
    T.isnil(L.driver:GetScript("OnUpdate"), "nothing left moving")
    T.near(L.card:GetWidth(), L.WIDTH, 0.5)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
    stub.LeaveCombat()
    stub.secure = false
end)

T.test("leader drawer: role check isn't for a battleground", function()
    local _, ns = login("leader")
    stub.inBattleground = true
    ns.Leader.Refresh()
    T.truthy(ns.Leader.readyButtons[2].button.off)
    T.falsy(ns.Leader.readyButtons[1].button.off, "ready check still works")
    stub.inBattleground = nil
end)

-- ---------------------------------------------------------------------
-- The pull timer
-- ---------------------------------------------------------------------

-- The game's TimerTracker with a player countdown running in its frame.
local function gameTimer()
    local t = CreateFrame("Frame", "TimerTrackerTimer1", UIParent)
    t.type, t.isFree = Enum.StartTimerType.PlayerCountdown, false
    _G.TimerTracker = { timerList = { t } }
    return t
end

local function run(P, seconds)
    local d = P.frame
    for _ = 1, math.floor(seconds / 0.05) do
        stub.Advance(0.05)
        for _, c in ipairs({ d:GetChildren() }) do
            local f = c:GetScript("OnUpdate")
            if f then f(c, 0.05) end
        end
    end
end

T.test("pull timer: a countdown shows ours, the game's frame goes see-through", function()
    local _, ns = login("member")
    local P, t = ns.Pull, gameTimer()
    stub.FireEvent("START_PLAYER_COUNTDOWN", "Player-1", 10, 10, true, "Lead")
    T.truthy(P.frame:IsShown())
    T.truthy(P.Running())
    T.eq(t:GetAlpha(), 0, "the game's bar and numbers hidden")
    run(P, 7.5)
    T.eq(tostring(P.num:GetText()), "3", "three left")
    T.eq(P.num:GetTextColor(), (DaylightUI.Style.Accent()), "the last three in the accent")
    run(P, 3)
    T.falsy(P.Running(), "done")
    T.eq(t:GetAlpha(), 1, "the game's frame back for its next timer")
end)

T.test("pull timer: cancel hides it", function()
    local _, ns = login("member")
    local P, t = ns.Pull, gameTimer()
    stub.FireEvent("START_PLAYER_COUNTDOWN", "Player-1", 10, 10, true, "Lead")
    stub.FireEvent("CANCEL_PLAYER_COUNTDOWN", "Player-1", true, "Lead")
    T.falsy(P.Running())
    T.eq(t:GetAlpha(), 1)
end)

T.test("pull timer: secret seconds leave the game's own, unless we sent it", function()
    local _, ns = login("leader")
    local P, t = ns.Pull, gameTimer()
    stub.FireEvent("START_PLAYER_COUNTDOWN", stub.Secret("Player-1"), stub.Secret(10), stub.Secret(10), true, stub.Secret("Lead"))
    T.falsy(P.Running(), "someone else's: the game's shows")
    T.eq(t:GetAlpha(), 1)
    ns.Leader.Open()
    ns.Leader.pullButtons[3].button:Click()      -- 15
    stub.FireEvent("START_PLAYER_COUNTDOWN", stub.Secret("Player-1"), stub.Secret(15), stub.Secret(15), true, stub.Secret("Me"))
    T.truthy(P.Running(), "ours: we know it")
    T.eq(t:GetAlpha(), 0)
end)

T.test("pull timer: switched off, the game's own shows", function()
    local DUI, ns = login("member")
    local t = gameTimer()
    DUI:Set("UnitFrames", "pull.enabled", false)
    stub.FireEvent("START_PLAYER_COUNTDOWN", "Player-1", 10, 10, true, "Lead")
    T.falsy(ns.Pull.Running())
    T.eq(t:GetAlpha(), 1)
    T.truthy(DUI.Movers.Get("unitframes.pull"), "it has an unlock handle")
end)

-- ---------------------------------------------------------------------
-- Ready check answers on the tiles
-- ---------------------------------------------------------------------

local function raidTile(ns, unit, data)
    local b = CreateFrame("Button", "DaylightUIRaidHeaderUnitButton3", ns.Raid.header)
    b:SetAttribute("unit", unit)
    stub.units[unit] = data
    ns.Raid.header.initialConfigFunction(ns.Raid.header, b:GetName())
    return b
end

T.test("ready check: each tile shows its answer, no answer turns to not ready, then they go", function()
    local DUI, ns = login("leader")
    DUI:Set("general", "motion", false)
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR", ready = "waiting" })
    T.falsy(b.readyIcon:IsShown(), "nothing before a check")
    stub.FireEvent("READY_CHECK", "Me", 35)
    T.truthy(b.readyIcon:IsShown())
    T.eq(b.readyIcon:GetTexture(), DUI.MEDIA .. "status-waiting.png")
    stub.units.raid2.ready = "ready"
    stub.FireEvent("READY_CHECK_CONFIRM", "raid2", true)
    stub.RunTimers()
    T.eq(b.readyIcon:GetTexture(), DUI.MEDIA .. "status-ready.png")
    local c = DUI.Style.INK.GOOD
    T.eq(select(2, b.readyIcon:GetVertexColor()), c[2], "in the good color")
    stub.units.raid2.ready = "waiting"
    stub.FireEvent("READY_CHECK_FINISHED", false)
    T.eq(b.readyIcon:GetTexture(), DUI.MEDIA .. "status-notready.png", "no answer at the end = not ready")
    stub.RunTimers()
    T.falsy(b.readyIcon:IsShown(), "gone a few seconds later")
end)

T.test("ready check: the icon eases away on a tile faded by a secret range answer", function()
    local DUI, ns = login("leader")
    DUI:Set("general", "motion", true)
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR", ready = "waiting",
        party = true, inRange = stub.Secret(false) })
    ns.UF.UpdateRange(b)
    T.truthy(issecretvalue(b.readyIcon:GetAlpha()), "the tile's range fade makes its icons' alpha secret")
    stub.FireEvent("READY_CHECK", "Me", 35)
    stub.units.raid2.ready = "ready"
    stub.FireEvent("READY_CHECK_CONFIRM", "raid2", true)
    stub.FireEvent("READY_CHECK_FINISHED", false)
    stub.errors = {}
    stub.RunTimers()
    local d = DUI.Motion.Driver()
    for _ = 1, 60 do
        if not (d and d:GetScript("OnUpdate")) then break end
        stub.RunOnUpdate(d, 1 / 60)
    end
    T.eq(#stub.errors, 0, stub.errors[1])
    T.falsy(b.readyIcon:IsShown(), "gone after the check")
end)

T.test("ready check: placed on its spot, size from the settings, switchable", function()
    local DUI, ns = login("leader")
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR", ready = "ready" })
    T.near(b.readyIcon:GetWidth(), 14, 0.01)
    local _, rel = b.readyIcon:GetPoint(1)
    T.eq(rel, b.health, "on the bar's right edge")
    DUI:Set("UnitFrames", "raid.readySize", 20)
    T.near(b.readyIcon:GetWidth(), 20, 0.01)
    stub.FireEvent("READY_CHECK", "Me", 35)
    T.truthy(b.readyIcon:IsShown())
    DUI:Set("UnitFrames", "raid.showReady", false)
    T.falsy(b.readyIcon:IsShown(), "off: nothing")
end)

T.test("summon: a raid tile shows a pending summon, its answer, then nothing", function()
    local DUI, ns = login("leader")
    DUI:Set("general", "motion", false)
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR" })
    T.falsy(b.summonIcon:IsShown(), "nothing before a summon")
    stub.units.raid2.summon = "Pending"
    stub.FireEvent("INCOMING_SUMMON_CHANGED", "raid2")
    stub.RunTimers()
    T.truthy(b.summonIcon:IsShown())
    T.eq(b.summonIcon:GetTexture(), DUI.MEDIA .. "status-summon.png")
    local _, rel, rp = b.summonIcon:GetPoint(1)
    T.eq(rel, b.health)
    T.eq(rp, "CENTER", "in the middle of the bar")
    stub.units.raid2.summon = "Accepted"
    stub.FireEvent("INCOMING_SUMMON_CHANGED", "raid2")
    stub.RunTimers()
    T.eq(select(2, b.summonIcon:GetVertexColor()), DUI.Style.INK.GOOD[2], "accepted in the good color")
    stub.units.raid2.summon = "Declined"
    stub.FireEvent("INCOMING_SUMMON_CHANGED", "raid2")
    stub.RunTimers()
    T.eq(select(1, b.summonIcon:GetVertexColor()), DUI.Style.INK.BAD[1], "declined in the bad color")
    stub.units.raid2.summon = nil
    stub.FireEvent("INCOMING_SUMMON_CHANGED", "raid2")
    stub.RunTimers()
    T.falsy(b.summonIcon:IsShown(), "gone when it's over")
    stub.units.raid2.summon = "Pending"
    DUI:Set("UnitFrames", "raid.showSummon", false)
    stub.FireEvent("INCOMING_SUMMON_CHANGED", "raid2")
    stub.RunTimers()
    T.falsy(b.summonIcon:IsShown(), "off: nothing")
end)

T.test("summon: a party tile shows one too", function()
    local DUI, ns = login("leader", { party = true })
    DUI:Set("general", "motion", false)
    stub.units.party1 = { name = "Kaladin", isPlayer = true, class = "HUNTER", health = 5, maxHealth = 10 }
    local h = ns.Party.header
    local b = CreateFrame("Button", "DaylightUIPartyHeaderUnitButton1", h)
    h.initialConfigFunction(h, b:GetName())
    b:SetAttribute("unit", "party1")
    stub.RunTimers()
    stub.units.party1.summon = "Pending"
    stub.FireEvent("INCOMING_SUMMON_CHANGED", "party1")
    stub.RunTimers()
    T.truthy(b.summonIcon and b.summonIcon:IsShown())
end)

T.test("rez: a dead raid tile shows the angel while cast, green once it lands, gone when alive", function()
    local DUI, ns = login("leader")
    DUI:Set("general", "motion", false)
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR", dead = true, health = 0 })
    T.falsy(b.rezIcon:IsShown(), "nothing before a rez")
    stub.units.raid2.rez = true
    stub.FireEvent("INCOMING_RESURRECT_CHANGED", "raid2")
    stub.RunTimers()
    T.truthy(b.rezIcon:IsShown())
    T.eq(b.rezIcon:GetTexture(), DUI.MEDIA .. "status-rez.png")
    local _, rel, rp = b.rezIcon:GetPoint(1)
    T.eq(rel, b.health)
    T.eq(rp, "LEFT", "on the bar's left by default")
    T.eq(select(1, b.rezIcon:GetVertexColor()), (DUI.Style.Pop()), "in the accent while cast")
    -- The cast lands: the game stops saying so, but they still have the offer.
    stub.units.raid2.rez = nil
    stub.FireEvent("INCOMING_RESURRECT_CHANGED", "raid2")
    stub.RunTimers()
    T.truthy(b.rezIcon:IsShown(), "kept while they can accept")
    T.eq(select(2, b.rezIcon:GetVertexColor()), DUI.Style.INK.GOOD[2], "landed in the good color")
    -- They accept: alive again, the angel goes.
    stub.units.raid2.dead, stub.units.raid2.health = false, 10
    stub.FireEvent("UNIT_HEALTH", "raid2")
    stub.RunTimers()
    T.falsy(b.rezIcon:IsShown(), "gone once alive")
end)

T.test("rez: an offer nobody accepts runs out, and the switch turns it off", function()
    local DUI, ns = login("leader")
    DUI:Set("general", "motion", false)
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR", dead = true, health = 0 })
    stub.units.raid2.rez = true
    stub.FireEvent("INCOMING_RESURRECT_CHANGED", "raid2")
    stub.RunTimers()
    stub.units.raid2.rez = nil
    stub.FireEvent("INCOMING_RESURRECT_CHANGED", "raid2")
    stub.RunTimers()
    T.truthy(b.rezIcon:IsShown())
    stub.Advance(ns.UF.REZ_OFFER + 1)
    stub.FireEvent("INCOMING_RESURRECT_CHANGED", "raid2")
    stub.RunTimers()
    T.falsy(b.rezIcon:IsShown(), "the offer ran out")
    stub.units.raid2.rez = true
    DUI:Set("UnitFrames", "raid.showRez", false)
    stub.FireEvent("INCOMING_RESURRECT_CHANGED", "raid2")
    stub.RunTimers()
    T.falsy(b.rezIcon:IsShown(), "off: nothing")
end)

T.test("rez: the Party and Raid pages' preview tiles show one", function()
    local _, ns = login("leader")
    T.eq(ns.Raid.FullSample().rez, "cast")
    T.eq(ns.Party.FullSample().rez, "cast")
end)

T.test("ready check: the Raid page's preview tile shows one", function()
    local _, ns = login("leader")
    local s = ns.Raid.FullSample()
    T.eq(s.ready, "ready")
end)

-- ---------------------------------------------------------------------
-- Practice: test mode with no group (/dui leader)
-- ---------------------------------------------------------------------

T.test("practice: /dui leader test opens the drawer on the sample raid and plays a ready check, then a pull", function()
    local DUI, ns = login("alone")
    DUI:Set("general", "motion", false)
    stub.groupCalls = {}
    DUI.RunCommand("leader test")
    stub.RunTimers()
    local L = ns.Leader
    T.truthy(DUI.testMode, "test mode on")
    T.truthy(L.tab:IsShown(), "the tab beside the sample raid")
    T.truthy(L.open, "the drawer open")
    T.truthy(ns.Raid.group.preview[1]:IsShown(), "beside the sample raid")
    T.truthy(ns.Pull.Running(), "then a pull")
    T.eq(#stub.groupCalls, 0, "nothing asked of the game")
    DUI.SetTestMode(false)
end)

T.test("practice: the drawer's buttons play samples, role check dims", function()
    local DUI, ns = login("alone")
    DUI:Set("general", "motion", false)
    DUI.SetTestSolo({ "raid" })
    stub.RunTimers()
    local L = ns.Leader
    L.Open()
    stub.groupCalls = {}
    L.readyButtons[1].button:Click()
    L.pullButtons[2].button:Click()
    T.eq(#stub.groupCalls, 0, "practice asks the game nothing")
    local waiting = 0
    for _, b in ipairs(ns.Raid.group.preview) do
        if b:IsShown() and b.readyIcon:IsShown() then waiting = waiting + 1 end
    end
    T.truthy(waiting > 0, "a ? on each sample tile")
    stub.RunTimers()
    T.falsy(ns.Raid.group.preview[1].readyIcon:IsShown(), "and gone after the check")
    T.truthy(ns.Pull.Running(), "a sample pull")
    T.truthy(L.readyButtons[2].button.off, "no role check to practice")
    L.pullButtons[#L.pullButtons].button:Click()
    T.falsy(ns.Pull.Running(), "Cancel stops it")
end)

T.test("practice: in a group /dui leader test says so and changes nothing", function()
    local DUI = login("leader")
    DUI.RunCommand("leader test")
    T.falsy(DUI.testMode)
end)

T.test("practice: /dui leader test party uses the sample party", function()
    local DUI, ns = login("alone")
    DUI:Set("general", "motion", false)
    DUI.RunCommand("leader test party")
    stub.RunTimers()
    T.truthy(ns.Leader.tab:IsShown())
    T.truthy(ns.Leader.open)
end)

-- ---------------------------------------------------------------------
-- /dui leader: open it by hand
-- ---------------------------------------------------------------------

T.test("/dui leader opens and closes the drawer for a leader", function()
    local DUI, ns = login("leader")
    DUI:Set("general", "motion", false)
    DUI.RunCommand("leader")
    T.truthy(ns.Leader.open)
    DUI.RunCommand("leader")
    T.falsy(ns.Leader.open)
    T.truthy(ns.Leader.tab:IsShown(), "a leader keeps the tab")
end)

T.test("/dui leader: a party member gets the markers; the tab goes when closed", function()
    local DUI, ns = login("member", { party = true })
    DUI:Set("general", "motion", false)
    T.falsy(ns.Leader.tab and ns.Leader.tab:IsShown(), "no tab of its own")
    DUI.RunCommand("leader")
    local L = ns.Leader
    T.truthy(L.tab:IsShown())
    T.truthy(L.open)
    T.truthy(L.readyButtons[1].button.off, "ready check is the leader's")
    T.truthy(L.pullButtons[1].button.off, "so is the pull")
    T.truthy(_G.DaylightUILeaderTarget1:IsVisible(), "markers to click")
    DUI.RunCommand("leader")
    T.falsy(L.tab:IsShown(), "closed: the tab goes")
end)

-- A party member, not the leader, with a role.
local function member(role, opts)
    opts = opts or {}
    return stub.Load({ module = true, before = function()
        stub.units.player = { name = "Me", class = "WARRIOR", isPlayer = true, role = role }
        stub.SetGroup(true, opts.raid == true, opts.raid and 10 or 5)
    end })
end

T.test("a party's tank gets the markers without leading; a raid's doesn't", function()
    local DUI, ns = member("TANK")
    local L = ns.Leader
    T.truthy(L.tab and L.tab:IsShown(), "the tank has the tab")
    DUI:Set("general", "motion", false)
    L.Open()
    T.truthy(L.open)
    T.truthy(_G.DaylightUILeaderTarget1:IsVisible(), "markers to click")
    T.truthy(L.readyButtons[1].button.off, "ready check is still the leader's")
    T.truthy(L.pullButtons[1].button.off, "so is the pull")
    L.Close(true)
    T.truthy(L.tab:IsShown(), "closed: the tab stays, unlike /dui leader's")

    _, ns = member("TANK", { raid = true })
    T.falsy(ns.Leader.tab and ns.Leader.tab:IsShown(), "the game lets only a raid's leader and assists mark")
    _, ns = member("HEALER")
    T.falsy(ns.Leader.tab and ns.Leader.tab:IsShown(), "a healer who doesn't lead gets nothing")
end)

T.test("the tab follows your role, keeps it while the role is secret", function()
    local DUI, ns = member("DAMAGER")
    local L = ns.Leader
    T.falsy(L.tab and L.tab:IsShown(), "damage: no tab")
    stub.units.player.role = "TANK"
    stub.FireEvent("PLAYER_ROLES_ASSIGNED")
    stub.RunTimers()
    T.truthy(L.tab and L.tab:IsShown(), "picked tank: the tab comes")
    stub.units.player.role = stub.Secret("TANK")
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.truthy(L.tab:IsShown(), "a secret role (a restricted map) keeps the last plain one")
    DUI:Set("general", "motion", false)
    stub.units.player.role = "DAMAGER"
    stub.FireEvent("PLAYER_ROLES_ASSIGNED")
    stub.RunTimers()
    T.falsy(L.tab:IsShown(), "back to damage: the tab goes")
end)

T.test("Show leader tools: leading only, or anyone in a party", function()
    local DUI, ns = member("TANK")
    local L = ns.Leader
    DUI:Set("general", "motion", false)
    DUI:Set("UnitFrames", "leader.show", "lead")
    T.falsy(L.tab:IsShown(), "only while you lead")
    DUI:Set("UnitFrames", "leader.show", "party")
    T.truthy(L.tab:IsShown(), "in a party")
    DUI, ns = member("HEALER")
    DUI:Set("UnitFrames", "leader.show", "party")
    T.truthy(ns.Leader.tab and ns.Leader.tab:IsShown(), "any role")
    DUI, ns = member("HEALER", { raid = true })
    DUI:Set("UnitFrames", "leader.show", "party")
    T.falsy(ns.Leader.tab and ns.Leader.tab:IsShown(), "not a raid member without assist")
end)

T.test("/dui leader: a raid member can't, alone it points to the test", function()
    local DUI, ns = login("member")
    DUI.RunCommand("leader")
    T.falsy(ns.Leader.open)
    _, ns = login("alone")
    DaylightUI.RunCommand("leader")
    T.falsy(ns.Leader.open)
    T.falsy(DaylightUI.testMode)
end)

T.test("ready check: a tile answering ready shines; everyone ready ripples a light across them", function()
    local DUI, ns = login("leader")
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR", ready = "waiting" })
    b:Show()
    stub.FireEvent("READY_CHECK", "Me", 35)
    local h = b.moments and b.moments.body
    T.falsy(h and h.light:IsShown(), "waiting: nothing")
    stub.units.raid2.ready = "ready"
    stub.FireEvent("READY_CHECK_CONFIRM", "raid2", true)
    stub.RunTimers()
    h = b.moments and b.moments.body
    T.truthy(h and h.light:IsShown(), "answering ready shines")
    local c = DUI.Style.INK.GOOD
    T.near(select(2, h.light:GetVertexColor()), c[2], 0.001, "in the good color")
    T.truthy(ns.Moments.EveryoneReady(), "the only tile shown is ready")
    stub.FireEvent("READY_CHECK_FINISHED", false)
    local r, g = DUI.Style.Accent()
    T.near(select(2, h.light:GetVertexColor()), g, 0.001, "everyone ready: the accent runs across")
end)

T.test("ready check: an answer that lands as it ends gets the ripple alone, not cut off by its own light", function()
    local DUI, ns = login("leader")
    local b = raidTile(ns, "raid2", { name = "Adolin", isPlayer = true, class = "WARRIOR", ready = "waiting" })
    b:Show()
    stub.FireEvent("READY_CHECK", "Me", 35)
    stub.units.raid2.ready = "ready"
    local real, lit = ns.Moments.Ready, 0
    ns.Moments.Ready = function(...) lit = lit + 1; return real(...) end
    stub.FireEvent("READY_CHECK_FINISHED", false)
    ns.Moments.Ready = real
    T.eq(lit, 0, "no single light the ripple would restart")
    local h = b.moments and b.moments.body
    local _, g = DUI.Style.Accent()
    T.truthy(h and h.light:IsShown(), "the ripple runs")
    T.near(select(2, h.light:GetVertexColor()), g, 0.001)
    T.eq(b.readyStatus, "ready", "the answer still shows")
end)

T.test("leader card: long button texts wrap onto a new line instead of spilling", function()
    local _, ns = login("leader")
    local lines = ns.Leader.Wrap({ 60, 60 }, 232, 6)
    T.eq(#lines, 1, "two short ones share a line")
    lines = ns.Leader.Wrap({ 140, 140 }, 232, 6)
    T.eq(#lines, 2, "two long ones take a line each")
    lines = ns.Leader.Wrap({ 40, 40, 40, 70 }, 232, 6)
    T.eq(#lines, 1, "the pull row fits one line")
    lines = ns.Leader.Wrap({ 40, 40, 40, 140 }, 232, 6)
    T.eq(#lines, 2, "a long Cancel drops to its own line")
    T.eq(#lines[2], 1)
    T.eq(#ns.Leader.Wrap({}, 232, 6), 0)
end)

T.test("leader card: Ready and Role are our own icons, not words, so no language breaks them", function()
    local DUI, ns = login("leader")
    local function pieces(b)
        local out = {}
        for _, c in ipairs({ b:GetChildren() }) do
            for _, r in ipairs({ c:GetRegions() }) do
                if r.GetTexture and r:GetTexture() then out[#out + 1] = r end
            end
        end
        return out
    end
    local ready = pieces(ns.Leader.readyButtons[1].button)
    T.eq(#ready, 1, "one tick")
    T.eq(ready[1]:GetTexture(), DUI.MEDIA .. "ui-check.png")
    T.eq(ns.Leader.readyButtons[1].button.text:GetText(), "", "no words on it")
    local roles = pieces(ns.Leader.readyButtons[2].button)
    T.eq(#roles, 3, "tank, healer, damage")
    for _, r in ipairs(roles) do T.eq(r:GetTexture(), ns.UF.ROLE_ICON_TEXTURE) end
    -- The strip fits inside the button's fill (24 high, a 3 px band round it).
    T.truthy(ns.Leader.ICON_SIZE <= ns.Leader.BUTTON_H - 6, "icons stay inside the button")
end)

T.test("leader card: someone not leading sees only the markers, lead passed mid-fight brings the rest after it", function()
    local DUI, ns = member("TANK")
    local L = ns.Leader
    DUI:Set("general", "motion", false)
    L.Open()
    T.falsy(L.readyButtons[1].button:IsVisible(), "no ready check for a member")
    T.falsy(L.pullButtons[1].button:IsVisible(), "no pull timer either")
    T.truthy(_G.DaylightUILeaderTarget1:IsVisible(), "the markers stay")
    local memberH = L.card:GetHeight()
    -- Slim: the chevron still has a spot above the first marker row.
    DUI:Set("UnitFrames", "leader.slim", true)
    stub.RunTimers()
    local top = select(5, L.slimButton:GetPoint(1))
    local marks = L.markerSections[1]
    T.truthy(-top + L.SLIM_BUTTON - L.SLIM_INSET <= marks.y + 0.5,
        "the chevron sits above the markers: " .. (-top) .. " vs " .. marks.y)
    DUI:Set("UnitFrames", "leader.slim", false)
    stub.RunTimers()

    -- Lead passes to you in a fight: the card can't change shape until it ends.
    stub.EnterCombat()
    stub.units.player.leader = true
    stub.FireEvent("PARTY_LEADER_CHANGED")
    stub.RunTimers()
    T.falsy(L.readyButtons[1].button:IsVisible(), "nothing moves in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(L.readyButtons[1].button:IsVisible(), "the leader's rows come after it")
    T.truthy(L.pullButtons[1].button:IsVisible())
    T.truthy(L.card:GetHeight() > memberH + 40, "the card grows for them")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("leader card: world markers look like the beacons on the ground, target markers don't", function()
    local _, ns = login("leader")
    ns.Leader.Open()
    for k = 1, 8 do
        local w = _G["DaylightUILeaderWorld" .. k]
        T.truthy(type(w.beacon) == "table" and w.beacon.pool and w.beacon.beam, "world marker " .. k .. " has a beacon")
        T.truthy(w.beacon.pool:IsVisible() and w.beacon.beam:IsVisible())
        local r, g, b = w.beacon.pool:GetVertexColor()
        T.falsy(r == 1 and g == 1 and b == 1, "tinted in the marker's own color")
        T.falsy(_G["DaylightUILeaderTarget" .. k].beacon, "target marker " .. k .. " stays plain")
    end
    -- Skull is the first world button and the last icon.
    local r, g, b = _G.DaylightUILeaderWorld1.beacon.pool:GetVertexColor()
    local want = ns.Leader.BEACON[8]
    T.near(r, want[1], 0.01); T.near(g, want[2], 0.01); T.near(b, want[3], 0.01)
end)

-- Controller mode: the game's focus manager, with no window on the D-pad.
local function controller(on)
    local m = { shownFrames = {}, isUIFocused = false }
    function m:FrameShown(f) self.shownFrames[#self.shownFrames + 1] = f end
    function m:FrameHidden(f)
        for i, v in ipairs(self.shownFrames) do if v == f then table.remove(self.shownFrames, i) break end end
    end
    _G.GamepadMode = { FrameControlsManager = m }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
    return m
end

T.test("leader card: the controller's left menu button opens it, while no window has the D-pad", function()
    local DUI, ns = login("leader", { party = true })
    local m = controller(true)
    ns.Leader.SetupPad()   -- as at login
    local key = DUI.Pad.KeyOf("MENU_LEFT")
    ns.Leader.PadBind()
    T.eq(stub.overrides[key] and stub.overrides[key].click, "DaylightUILeaderTab")
    T.eq((ns.Leader.PadBound()), true)
    stub.PressKey(key)
    T.truthy(ns.Leader.open, "the button opens the card")
    ns.Leader.PadBind()   -- the game's Gamepad.RefreshFrameFocus, as the card takes the D-pad
    T.eq(stub.overrides[key], nil, "not bound while the card is open")
    ns.Leader.Close(true)
    m.shownFrames = { {} }   -- another window has the D-pad
    ns.Leader.PadBind()
    T.eq(stub.overrides[key], nil, "a window on the D-pad keeps the button")
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

T.test("leader card: with mouse and keyboard its controller bindings are never touched", function()
    _G.GamepadMode, _G.InputUtil = nil, nil
    local DUI, ns = login("leader", { party = true })
    local cleared, clear = 0, _G.ClearOverrideBindings
    _G.ClearOverrideBindings = function(owner) cleared = cleared + 1; return clear(owner) end
    for _ = 1, 5 do stub.FireEvent("CURRENT_SPELL_CAST_CHANGED") end
    ns.Leader.PadBind()
    _G.ClearOverrideBindings = clear
    T.eq(cleared, 0)
    T.eq(stub.overrides[DUI.Pad.KeyOf("MENU_LEFT")], nil)
end)

T.test("leader card: leaving controller mode lets go of the button once", function()
    local DUI, ns = login("leader", { party = true })
    controller(true)
    ns.Leader.SetupPad()
    local key = DUI.Pad.KeyOf("MENU_LEFT")
    ns.Leader.PadBind()
    T.truthy(stub.overrides[key])
    _G.GamepadMode, _G.InputUtil = nil, nil
    ns.Leader.PadBind()
    T.eq(stub.overrides[key], nil)
    T.eq((ns.Leader.PadBound()), false)
end)

-- No profile flag: set up in every profile, and with mouse and keyboard the
-- button stays the game's.
T.test("leader card: with mouse and keyboard the button stays the game's", function()
    local DUI, ns = login("leader", { party = true })
    T.falsy(DUI.DB.General().padFeatures, "a profile without the flag")
    _G.GamepadMode, _G.InputUtil = nil, nil
    ns.Leader.SetupPad()
    local key = DUI.Pad.KeyOf("MENU_LEFT")
    ns.Leader.PadBind()
    T.eq(stub.overrides[key], nil, "the game's raid manager keeps it")
    T.eq((ns.Leader.PadBound()), false)
    controller(true)
    ns.Leader.PadBind()
    T.eq(stub.overrides[key] and stub.overrides[key].click, "DaylightUILeaderTab", "the controller turned on: the card's")
    _G.GamepadMode, _G.InputUtil = nil, nil
    ns.Leader.PadBind()
end)
