local stub = require("stub")
local LW = require("lfgworld")

-- Location in the group finder: a quiet /who for one player (Lfg/Lookup.lua). The
-- game's Who list opens its window on every answer, so the lookup's answer must
-- never reach it, never turn or open Daylight UI's window, and never take the Who
-- page's own results.

local function load(spec)
    stub.Load({ before = LW.world(spec) })
    return stub.lfg
end

-- Advances one game frame: timers, the follower, the moves.
local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

local function open(ns)
    LW.Toggle(1)
    frame(20)
    return ns.Window.frame
end

local function tab(ns, id)
    stub.Key(function() ns.Window.ShowTab(id, true) end)
    frame(20)
end

-- The tab a lookup is clicked from: Whispers once it's there.
local function home(ns)
    local f = ns.Window.frame
    return (f and f.defs and f.defs.whispers) and "whispers" or "find"
end

-- Location clicked: the lookup asked inside the click.
local function ask(ns, name)
    local sent
    stub.Key(function() sent = ns.Lookup.Ask(name) end)
    return sent
end

local function rows(stack, kind)
    local out = {}
    for _, b in ipairs(stack.used) do
        if b:IsShown() and b.spec and b.spec.kind == kind then out[#out + 1] = b end
    end
    return out
end

local function bare(s) return ((s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function whoNames(ns)
    local out = {}
    for _, b in ipairs(rows(ns.Who.page.stack, "person")) do out[#out + 1] = b.spec.person.name end
    return table.concat(out, ", ")
end

local function blocked()
    for _, e in ipairs(stub.errors) do if tostring(e):find("ADDON_ACTION_BLOCKED", 1, true) then return e end end
    return nil
end

local function last(kind)
    local calls = LW.Calls(kind)
    return calls[#calls]
end

local function now() return (GetServerTime or time)() end

T.test("lfg: Location shows the zone in the row and its tooltip says how long ago", function()
    local ns = load()
    open(ns)
    local L = ns.Lookup
    T.eq(L.WAIT, 5)
    T.eq(L.MAX, 50)
    local fired = {}
    DaylightUI.On("LfgLookup", function(key) fired[#fired + 1] = key end)
    T.isnil(L.State("Mira Dawnsong"), "never asked")
    local title, line = L.Tip("Mira Dawnsong")
    T.truthy(title and line, "a tooltip before any answer")
    T.falsy(line:find("ago", 1, true), "nothing to date yet: " .. line)
    T.eq(ask(ns, "Mira Dawnsong"), true, "the question went out")
    T.eq(L.State("Mira Dawnsong"), "searching")
    T.truthy(L.Busy())
    local sent = LW.Calls("SendWho")
    T.eq(#sent, 1)
    T.eq(sent[1][1], '"Mira Dawnsong"', "the quoted full name")
    T.eq(sent[1][2], Enum.SocialWhoOrigin.Social)
    T.eq(last("SetWhoToUi")[1], true, "the answer to the UI, not chat lines")
    frame(2)
    local state, zone, at = L.State("Mira Dawnsong")
    T.eq(state, "found")
    T.eq(zone, "Westfall")
    T.eq(at, now(), "when it was asked")
    T.falsy(L.Busy(), "free to ask again")
    T.eq(L.State("Mira-Dawnsong"), "found", "the link form is the same player")
    T.eq(L.State("  Mira   Dawnsong "), "found", "so is a name with stray spaces")
    T.truthy(#fired >= 2, "LfgLookup fired as it went out and as it came back")
    T.eq(fired[1], fired[#fired], "with the player's key")
    stub.Advance(30)
    local _, ago = L.Tip("Mira Dawnsong")
    T.eq(bare(ago), "Looked up 1 min ago. Click to look again.", "under a minute counts as one")
    stub.Advance(150)
    _, ago = L.Tip("Mira Dawnsong")
    T.eq(bare(ago), "Looked up 3 min ago. Click to look again.")
    -- A name the server sends with a realm on the end is still theirs.
    T.eq(ask(ns, "Tuk Ironhide"), true)
    frame(2)
    state, zone = L.State("Tuk Ironhide")
    T.eq(state, "found")
    T.eq(zone, "Loch Modan")
    T.isnil(blocked(), tostring(blocked()))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: one lookup at a time: every Location is off while one is out", function()
    local ns = load({ whoHold = true })
    open(ns)
    local L = ns.Lookup
    T.eq(ask(ns, "Mira Dawnsong"), true)
    T.truthy(L.Busy(), "one out")
    T.eq(ask(ns, "Tuk Ironhide"), false, "a second waits its turn")
    T.eq(ask(ns, "Mira Dawnsong"), false, "the same one again too")
    T.eq(#LW.Calls("SendWho"), 1, "one question sent")
    T.isnil(L.State("Tuk Ironhide"), "the refused one shows nothing")
    LW.WhoAnswer()
    frame(2)
    T.falsy(L.Busy(), "answered: free again")
    T.eq(ask(ns, "Tuk Ironhide"), true)
    T.eq(#LW.Calls("SendWho"), 2)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Whether the client sends a short answer to chat lines once SetWhoToUi is off is
-- unknown (lfgworld's smallToChat), so this runs both ways.
for _, toChat in ipairs({ false, true }) do
    T.test("lfg: no answer in 5 s puts Location back, and a late answer opens nothing" .. (toChat and " (short answers to chat)" or " (every answer an event)"), function()
        local ns = load({ whoHold = true, smallToChat = toChat })
        local f = open(ns)
        local L = ns.Lookup
        ns.Window.Close()
        frame(20)
        T.falsy(LFGParentFrame:IsShown(), "both windows closed")
        T.eq(ask(ns, "Mira Dawnsong"), true)
        T.falsy(LFGWhoListFrame:IsEventRegistered("WHO_LIST_UPDATE"), "the game's hidden Who list hears nothing while it's out")
        frame(5)
        T.eq(L.State("Mira Dawnsong"), "searching", "still waiting before 5 s")
        stub.Advance(L.WAIT + 0.1)
        frame(2)
        T.isnil(L.State("Mira Dawnsong"), "given up: Location as before")
        T.falsy(L.Busy())
        T.eq(last("SetWhoToUi")[1], false, "/who answers go to chat again")
        -- The server answers after all.
        LW.WhoAnswer()
        frame(20)
        T.falsy(LFGParentFrame:IsShown(), "the game's window stays closed")
        T.falsy(DaylightUI.Win.IsOpen(f), "so does Daylight UI's")
        T.eq(#LW.Calls("GameWhoList"), 0, "the game's Who list never saw it")
        T.isnil(L.State("Mira Dawnsong"), "a late answer isn't read")
        stub.Advance(L.LATE + 1)
        frame(2)
        T.truthy(LFGWhoListFrame:IsEventRegistered("WHO_LIST_UPDATE"), "the game's Who list listens again")
        -- Given up with an earlier answer: that answer shows again.
        LW.state.whoHold = false
        ask(ns, "Mira Dawnsong")
        frame(2)
        T.eq(L.State("Mira Dawnsong"), "found")
        LW.state.whoHold = true
        ask(ns, "Mira Dawnsong")
        stub.Advance(L.WAIT + 0.1)
        frame(2)
        T.eq(L.State("Mira Dawnsong"), "found", "the last answer stays")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("lfg: a name /who doesn't find reads Not found", function()
    local ns = load()
    open(ns)
    local L = ns.Lookup
    T.eq(ask(ns, "Nobody Anywhere"), true)
    frame(2)
    local state, zone, at = L.State("Nobody Anywhere")
    T.eq(state, "notfound")
    T.isnil(zone)
    T.eq(at, now())
    -- Found, but the server can't say where.
    ask(ns, "Sela Moonbrook")
    frame(2)
    state, zone = L.State("Sela Moonbrook")
    T.eq(state, "notfound", "an empty zone reads Not found")
    T.isnil(zone)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a lookup leaves the window on Whispers", function()
    local ns = load()
    local f = open(ns)
    -- An earlier /who from chat left the game's window on its Who tab.
    LW.ChatWho()
    frame(20)
    T.eq(f.tab, "who")
    stub.Advance(5)
    local start = home(ns)
    tab(ns, start)
    T.eq(f.tab, start)
    local shown = #LW.Calls("ShowUIPanel")
    T.eq(ask(ns, "Mira Dawnsong"), true)
    frame(20)
    T.eq(ns.Lookup.State("Mira Dawnsong"), "found")
    T.eq(f.tab, start, "still on " .. start)
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.eq(#LW.Calls("GameWhoList"), 1, "the game's Who list never saw the answer")
    T.eq(#LW.Calls("ShowUIPanel"), shown, "nothing asked the game's window to show")
    T.falsy(ns.Window.WhoAsked(), "Daylight UI's own answer isn't a /who the player typed")
    -- Closed and opened by the key right after: the last page, not Who.
    ask(ns, "Tuk Ironhide")
    stub.RunTimersOnce()   -- the answer arrives
    LW.Close()
    frame(20)
    LW.Toggle()
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.eq(f.tab, start, "the key opens on the last page")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: closing the window before the answer keeps it closed", function()
    local ns = load({ whoHold = true })
    local f = open(ns)
    tab(ns, home(ns))
    T.eq(ask(ns, "Mira Dawnsong"), true)
    ns.Window.Close()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f))
    LW.WhoAnswer()
    frame(20)
    T.eq(ns.Lookup.State("Mira Dawnsong"), "found", "the answer is read")
    T.falsy(DaylightUI.Win.IsOpen(f), "Daylight UI's window stays closed")
    T.falsy(LFGParentFrame:IsShown(), "so does the game's")
    T.eq(#LW.Calls("GameWhoList"), 0)
    T.truthy(LFGWhoListFrame:IsEventRegistered("WHO_LIST_UPDATE"), "given back")
    T.eq(last("SetWhoToUi")[1], false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the Who page still shows its own last results after a lookup", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "who")
    local before = whoNames(ns)
    T.eq(before, "Daemon Process, Lava Flows")
    tab(ns, home(ns))
    ask(ns, "Mira Dawnsong")
    frame(20)
    T.eq(ns.Lookup.State("Mira Dawnsong"), "found")
    T.eq(C_FriendList.GetNumWhoResults(), 1, "the client's one list now holds the lookup's answer")
    tab(ns, "who")
    T.eq(#LW.Calls("SendWho"), 2, "Who doesn't ask again")
    T.eq(whoNames(ns), before, "its own results")
    T.truthy(bare(ns.Who.page.found:GetText()):find("2 found", 1, true), bare(ns.Who.page.found:GetText()))
    -- Closed and opened again on Who: still its own.
    ns.Window.Close()
    frame(20)
    LW.Toggle(3)
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.eq(f.tab, "who")
    T.eq(whoNames(ns), before, "after a reopen too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A frame registered during an event's dispatch doesn't hear it (seen in game); this
-- runs the old way too, so the code never leans on either.
for _, mode in ipairs({ "hears", "deaf" }) do
    T.test("lfg: a /who typed in chat during a lookup still opens the Who page (mid-dispatch " .. mode .. ")", function()
        local ns = load()
        stub.MidDispatch(mode)
        local f = open(ns)
        local start = home(ns)
        tab(ns, start)
        ns.Window.Close()
        frame(20)
        -- The lookup's answer first, the typed /who's in the same frame.
        T.eq(ask(ns, "Mira Dawnsong"), true)
        LW.ChatWho()
        frame(20)
        T.eq(ns.Lookup.State("Mira Dawnsong"), "found", "the lookup got its answer")
        T.truthy(DaylightUI.Win.IsOpen(f), "the typed /who opens the window")
        T.eq(f.tab, "who", "on Who")
        T.eq(#rows(ns.Who.page.stack, "person"), #LW.CROWD, "with the typed /who's answer")
        T.eq(last("SetWhoToUi")[1], true, "the Who page showing keeps /who answers coming to it")
        T.truthy(LFGWhoListFrame:IsEventRegistered("WHO_LIST_UPDATE"))
        ns.Window.Close()
        frame(20)
        stub.Advance(5)
        -- Typed a moment after the lookup's answer was read.
        ask(ns, "Mira Dawnsong")
        frame(20)
        LW.ChatWho()
        frame(20)
        T.truthy(DaylightUI.Win.IsOpen(f))
        T.eq(f.tab, "who")
        T.eq(#rows(ns.Who.page.stack, "person"), #LW.CROWD)
        T.truthy(LFGWhoListFrame:IsEventRegistered("WHO_LIST_UPDATE"))
        T.isnil(blocked(), tostring(blocked()))
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

-- LFG Forever's rule (wholookup.lua's OnEvent): any answer while the question is out is
-- its answer. So a /who typed just before the click whose answer comes first is taken
-- as the lookup's, and the lookup's own answer after it opens nothing.
T.test("lfg: a /who answered before the lookup's is taken as the lookup's, as LFG Forever does", function()
    local ns = load({ whoHold = true })
    local f = open(ns)
    local start = home(ns)
    tab(ns, start)
    LW.ChatWho({})   -- an empty /who, typed just before the click
    T.eq(ask(ns, "Tuk Ironhide"), true)
    LW.WhoAnswer()   -- the typed one's answer
    frame(2)
    T.eq(ns.Lookup.State("Tuk Ironhide"), "notfound", "read as the lookup's")
    LW.WhoAnswer()   -- the lookup's own, after it
    frame(20)
    T.eq(f.tab, start, "the window stays where it was")
    T.eq(#LW.Calls("GameWhoList"), 0, "the game's Who list saw neither")
    T.eq(ns.Lookup.State("Tuk Ironhide"), "notfound")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A quoted name finds the player; whether the server also sends others whose guild or
-- zone hold the same words is unknown (lfgworld's whoExtra).
T.test("lfg: a lookup's answer with other players in it is still the lookup's", function()
    local ns = load({ whoExtra = { LW.WHO[2], LW.WHO[1] } })
    local f = open(ns)
    local start = home(ns)
    tab(ns, start)
    local shown = #LW.Calls("ShowUIPanel")
    T.eq(ask(ns, "Mira Dawnsong"), true)
    frame(20)
    local state, zone = ns.Lookup.State("Mira Dawnsong")
    T.eq(state, "found")
    T.eq(zone, "Westfall", "the player's own row, found by name")
    T.eq(f.tab, start, "the window isn't turned to Who")
    T.eq(#LW.Calls("GameWhoList"), 0, "the game's Who list never saw it")
    T.eq(#LW.Calls("ShowUIPanel"), shown)
    -- Others only: Not found, and still nothing opens.
    stub.Advance(5)
    T.eq(ask(ns, "Nobody Anywhere"), true)
    frame(20)
    T.eq(ns.Lookup.State("Nobody Anywhere"), "notfound")
    T.eq(f.tab, start)
    T.eq(#LW.Calls("GameWhoList"), 0)
    -- The window closed: it stays closed.
    ns.Window.Close()
    frame(20)
    stub.Advance(5)
    ask(ns, "Tuk Ironhide")
    frame(20)
    T.eq(ns.Lookup.State("Tuk Ironhide"), "found")
    T.falsy(DaylightUI.Win.IsOpen(f))
    T.falsy(LFGParentFrame:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: no Location while the game switches the Who list off", function()
    local ns = load()
    open(ns)
    LW.state.rules[Enum.GameRule.IngameWhoListDisabled] = true
    local calls = #LW.Calls("SetWhoToUi")
    T.eq(ask(ns, "Mira Dawnsong"), false, "refused, as the game's /who does nothing")
    T.eq(#LW.Calls("SendWho"), 0)
    T.eq(#LW.Calls("SetWhoToUi"), calls, "the Who switch untouched")
    T.falsy(ns.Lookup.Busy())
    T.isnil(ns.Lookup.State("Mira Dawnsong"))
    T.truthy(LFGWhoListFrame:IsEventRegistered("WHO_LIST_UPDATE"))
    LW.state.rules[Enum.GameRule.IngameWhoListDisabled] = false
    T.eq(ask(ns, "Mira Dawnsong"), true, "back on: Location works")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: no Location for a hidden name", function()
    local ns = load()
    open(ns)
    local L = ns.Lookup
    local hidden = stub.Secret("Mira Dawnsong")
    T.eq(ask(ns, hidden), false, "a secret name is never asked about")
    T.isnil(L.State(hidden))
    T.noerror(function() L.Tip(hidden) end, "its tooltip doesn't error")
    for _, name in ipairs({ "", "   ", false }) do
        T.eq(ask(ns, name or nil), false, "no name: " .. tostring(name))
    end
    T.eq(ask(ns, 42), false, "not a name")
    T.eq(#LW.Calls("SendWho"), 0)
    T.falsy(L.Busy())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- SendWho is guessed to need a click (HasRestrictions): the fake game refuses it
-- anywhere else, so a timer or an answer that asked again would show here.
T.test("lfg: a lookup asks only from the click", function()
    local ns = load({ whoHold = true })
    open(ns)
    ask(ns, "Mira Dawnsong")
    LW.WhoAnswer()
    frame(5)
    ask(ns, "Tuk Ironhide")   -- this one never answers
    stub.Advance(ns.Lookup.WAIT + 1)
    frame(20)
    T.eq(#LW.Calls("SendWho"), 2, "no timer or answer asks again")
    T.falsy(ns.Lookup.Busy(), "given up")
    T.isnil(blocked(), tostring(blocked()))
end)

T.test("lfg: with the game's own window open on Who, a lookup leaves it listening", function()
    local ns = load({ enabled = false })
    LW.Toggle(3)
    frame(5)
    T.truthy(LFGWhoListFrame:IsVisible(), "the game's Who list shows")
    T.eq(ask(ns, "Mira Dawnsong"), true)
    T.truthy(LFGWhoListFrame:IsEventRegistered("WHO_LIST_UPDATE"), "a shown list is left alone")
    frame(5)
    T.eq(ns.Lookup.State("Mira Dawnsong"), "found")
    T.eq(last("SetWhoToUi")[1], true, "the shown list keeps its answers")
    T.truthy(LFGParentFrame:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Who's Sort (Lfg/Who.lua). The game's SortWho re-sorts the client's one list and
-- answers with WHO_LIST_UPDATE (lfgworld says where that comes from), and that list
-- holds Location's answer after a lookup: Sort orders the page's own last answer.
local MIXED = {
    { fullName = "Zed Ashwalker", fullGuildName = "", level = 12, raceStr = "Orc", classStr = "Warrior", area = "Durotar", filename = "WARRIOR" },
    { fullName = "Abby Lightfoot", fullGuildName = "", level = 18, raceStr = "Human", classStr = "Mage", area = "Elwynn Forest", filename = "MAGE" },
    { fullName = "Mog Fenwhistle", fullGuildName = "", level = 9, raceStr = "Gnome", classStr = "Druid", area = "Dun Morogh", filename = "DRUID" },
}

T.test("lfg: Who's Sort changes the order on screen", function()
    local ns = load({ who = MIXED })
    open(ns)
    tab(ns, "who")
    T.eq(whoNames(ns), "Mog Fenwhistle, Zed Ashwalker, Abby Lightfoot", "by level, the pick Sort by starts on")
    ns.Who.Sort("name")
    frame(5)
    T.eq(whoNames(ns), "Abby Lightfoot, Mog Fenwhistle, Zed Ashwalker", "by name")
    ns.Who.Sort("level")
    frame(5)
    T.eq(whoNames(ns), "Mog Fenwhistle, Zed Ashwalker, Abby Lightfoot", "by level")
    ns.Who.Sort("class")
    frame(5)
    T.eq(whoNames(ns), "Mog Fenwhistle, Abby Lightfoot, Zed Ashwalker", "by class")
    T.truthy(bare(ns.Who.page.found:GetText()):find("3 found", 1, true), bare(ns.Who.page.found:GetText()))
    -- The next answer comes sorted the same way.
    ns.Who.Sort("name")
    stub.Key(function() ns.Who.Send("") end)
    frame(5)
    T.eq(whoNames(ns), "Abby Lightfoot, Mog Fenwhistle, Zed Ashwalker", "a new answer keeps the pick")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: Who's Sort after a lookup still shows the page's own list", function()
    local ns = load({ who = MIXED })
    local f = open(ns)
    tab(ns, "who")
    tab(ns, home(ns))
    T.eq(ask(ns, "Mira Dawnsong"), true)
    frame(20)
    T.eq(ns.Lookup.State("Mira Dawnsong"), "found")
    tab(ns, "who")
    ns.Who.Sort("name")
    frame(20)
    T.eq(whoNames(ns), "Abby Lightfoot, Mog Fenwhistle, Zed Ashwalker", "the page's list, sorted, not the looked-up player")
    T.eq(f.tab, "who")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A Who page search right after a lookup that found no one: its answer (empty here)
-- is the page's, not the lookup's late one.
T.test("lfg: a Who search right after a Not found lookup still gets its answer", function()
    local ns = load({ who = {} })
    local f = open(ns)
    tab(ns, home(ns))
    T.eq(ask(ns, "Nobody Anywhere"), true)
    frame(5)
    T.eq(ns.Lookup.State("Nobody Anywhere"), "notfound")
    tab(ns, "who")   -- the first visit asks for your level
    T.falsy(ns.Who.searching, "the tab's own /who got its answer")
    stub.Key(function() ns.Who.Send("Nobody") end)
    frame(5)
    T.falsy(ns.Who.searching, "the answer came")
    T.truthy(ns.Who.page.note:IsShown(), "No one matches.")
    T.eq(f.tab, "who")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
