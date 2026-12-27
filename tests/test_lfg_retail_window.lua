local stub = require("stub")
local LR = require("lfgretail")

-- Retail's group finder window: its rail and every way of opening it.

local function load(spec)
    local DUI = stub.Load({ game = "retail", before = LR.world(spec) })
    LR.Settle(3)
    return DUI.Lfg.Retail, DUI
end
local function isOpen(R) return R.frame ~= nil and DaylightUI.Win.IsOpen(R.frame) end
local function on(R, id, why)
    T.truthy(isOpen(R), (why or id) .. ": the window is open")
    T.eq(R.page, id, why)
    T.eq(R.rail.picked, id, why)
end
local function shut(R, why) T.falsy(isOpen(R), why or "closed") end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function row(R, id) return R.rail.rows[id] end
local function press(R, id) stub.Key(function() row(R, id):Click() end); LR.Settle() end
local function ids(R)
    local out = {}
    for _, e in ipairs(R.rail.list) do if e.id then out[#out + 1] = e.id end end
    return table.concat(out, " ")
end

T.test("lfg retail: the rail lists the game's pages in its order, Mythic+ right under Dungeons", function()
    local R = load()
    LR.Key("finder")
    T.eq(ids(R), "dungeons keys raidfinder quick rated training find:1 find:2 find:3 find:121 find:pvp find:6 group whispers who")
    clean()
end)

T.test("lfg retail: a category the server adds later shows by itself", function()
    local R = load()
    LR.Key("finder")
    table.insert(LR.CATEGORIES, { 200, "Something New", 4 })
    LR.Event("LFG_LIST_AVAILABILITY_UPDATE")
    local got = ids(R)
    table.remove(LR.CATEGORIES)
    T.truthy(got:find("find:200", 1, true), got)
    T.eq(row(R, "find:200").name:GetText(), "Something New")
    clean()
end)

T.test("lfg retail: every opener lands on its own page", function()
    local OPENERS = {
        { "the group finder key", function() LR.Key("finder") end, "dungeons" },
        { "the dungeons key", function() LR.Key("dungeons") end, "dungeons" },
        { "the PvP key", function() LR.Key("pvp") end, "quick" },
        { "/dungeons and its chat link", function() LR.Call("ToggleLFDParentFrame"); LR.Settle() end, "dungeons" },
        { "/raidfinder", function() LR.Call("ToggleGroupFinderFrame", "GroupFinderFrame", RaidFinderFrame); LR.Settle() end, "raidfinder" },
        { "a battleground link", function() LR.Call("PVEFrame_ShowFrame", "PVPUIFrame", nil); LR.Settle() end, "quick" },
        { "the queue eye", function() LR.Call("LFGListUtil_OpenBestWindow", true); LR.Settle() end, "find:2" },
        { "a quest's eye", function() LR.Call("LFGListUtil_FindQuestGroup", 5, true); LR.Settle() end, "find:1" },
        { "a scenario's eye", function() LR.Call("LFGListUtil_FindScenarioGroup", 5, true); LR.Settle() end, "find:6" },
        { "an NPC", function() LR.Event("LFG_OPEN_FROM_GOSSIP", 9) end, "dungeons" },
        { "the guide's dungeon", function() LR.Event("AJ_DUNGEON_ACTION", 9) end, "dungeons" },
        { "the guide's raid", function() LR.Event("AJ_RAID_ACTION", 9) end, "raidfinder" },
        { "the guide's premade groups", function() LR.Event("AJ_PVE_LFG_ACTION") end, "find:2" },
        { "the guide's PvP groups", function() LR.Event("AJ_PVP_LFG_ACTION") end, "find:pvp" },
        { "the guide's battleground", function() LR.Event("AJ_PVP_ACTION", 1) end, "quick" },
        { "the guide's special battleground", function() LR.Event("AJ_PVP_SPECIAL_BG_ACTION") end, "quick" },
        { "the guide's skirmish", function() LR.Event("AJ_PVP_SKIRMISH_ACTION") end, "quick" },
        { "the guide's random battleground", function() LR.Event("AJ_PVP_RBG_ACTION") end, "quick" },
        { "the guide's training grounds", function() LR.Event("AJ_PVP_TRAINING_GROUNDS_ACTION") end, "training" },
    }
    for _, o in ipairs(OPENERS) do
        local R = load()
        o[2]()
        on(R, o[3], o[1])
        T.falsy(PVEFrame:IsVisible(), o[1] .. ": the game's stays out of sight")
        clean()
    end
end)

T.test("lfg retail: every opener also turns a window that is already open", function()
    local R = load()
    LR.Key("finder"); press(R, "whispers")
    LR.Event("AJ_RAID_ACTION", 9); on(R, "raidfinder")
    LR.Event("AJ_PVP_TRAINING_GROUNDS_ACTION"); on(R, "training")
    LR.Call("LFGListUtil_FindQuestGroup", 5, true); LR.Settle(); on(R, "find:1")
    clean()
end)

T.test("lfg retail: listed, the queue eye opens your group", function()
    local R = load({ listed = true })
    LR.Call("LFGListUtil_OpenBestWindow", true); LR.Settle()
    on(R, "group")
    LR.Call("LFGListUtil_OpenBestWindow", true); LR.Settle()
    shut(R, "and again closes it")
    clean()
end)

T.test("lfg retail: a key for the page you're on closes, for another page it switches", function()
    local R = load()
    LR.Key("dungeons"); on(R, "dungeons")
    LR.Key("dungeons"); shut(R)
    LR.Key("dungeons"); press(R, "quick"); on(R, "quick")
    LR.Key("dungeons"); on(R, "dungeons", "from PvP the dungeons key switches, though the game still thinks it is there")
    T.truthy(PVEFrame:IsShown(), "the game's is still open behind it")
    press(R, "rated")
    LR.Key("pvp"); shut(R, "on a PvP page the PvP key closes, though the game would switch to it")
    T.falsy(PVEFrame:IsShown(), "and the game's closed with it")
    LR.Key("pvp"); on(R, "rated", "the PvP key brings back the last PvP page")
    LR.Key("dungeons"); on(R, "dungeons")
    clean()
end)

T.test("lfg retail: the last page is remembered by the plain key", function()
    local R = load()
    LR.Key("finder"); press(R, "keys"); LR.Key("finder"); shut(R)
    LR.Key("finder"); on(R, "keys")
    clean()
end)

T.test("lfg retail: Escape closes both, after a page the game never knew about too", function()
    local R = load()
    LR.Key("dungeons"); LR.Escape(); shut(R); T.falsy(PVEFrame:IsShown())
    LR.Key("dungeons"); press(R, "quick"); LR.Key("dungeons"); on(R, "dungeons")
    LR.Escape(); shut(R, "kept open by us, Escape still closes it"); T.falsy(PVEFrame:IsShown())
    clean()
end)

T.test("lfg retail: opens, turns and closes in a fight", function()
    local R = load()
    stub.inCombat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    LR.Key("finder"); on(R, "dungeons")
    press(R, "find:3"); on(R, "find:3")
    LR.Key("dungeons"); shut(R, "a raids list is a page of the dungeons key's side, so that key closes")
    LR.Key("pvp"); on(R, "quick")
    stub.Key(function() R.frame.close:Click() end); LR.Settle(); shut(R)
    T.falsy(PVEFrame:IsShown())
    clean()
end)

T.test("lfg retail: a locked page is dim, says why, and does nothing on a click", function()
    local R = load({ level = 9, locked = { lfd = "Requires level 10.", lfr = "Requires level 80.", rated = "Requires level 90." } })
    LR.Key("finder")
    on(R, "find:2", "no dungeon finder yet: premade groups, as the game")
    T.truthy(row(R, "raidfinder").spec.dim)
    press(R, "raidfinder"); on(R, "find:2")
    local tip, was = CreateFrame("Frame", nil, UIParent), GameTooltip
    tip.lines = {}
    tip.SetOwner = function() end
    tip.IsOwned = function() return false end
    tip.AddLine = function(self, t) self.lines[#self.lines + 1] = tostring(t) end
    tip.SetText = tip.AddLine
    _G.GameTooltip = tip
    row(R, "raidfinder"):GetScript("OnEnter")(row(R, "raidfinder"))
    _G.GameTooltip = was
    local said = table.concat(tip.lines, " ")
    T.truthy(said:find("Requires level 80.", 1, true), said)
    LR.state.locked = {}
    LR.Event("PLAYER_LEVEL_CHANGED", 9, 10)
    T.falsy(row(R, "raidfinder").spec.dim, "leveling up unlocks it with the window open")
    press(R, "raidfinder"); on(R, "raidfinder")
    clean()
end)

T.test("lfg retail: Mythic+ is missing below the top level and locked between seasons", function()
    local R = load({ level = 80 })
    LR.Key("finder")
    T.falsy(ids(R):find("keys", 1, true))
    R = load({ season = false })
    LR.Key("finder")
    T.truthy(row(R, "keys").spec.dim)
    T.eq(R.Data.Locked("keys"), MYTHIC_PLUS_TAB_DISABLE_TEXT)
    clean()
end)

T.test("lfg retail: Remix has scenarios, and no Mythic+ or PvP", function()
    local R = load({ remix = true })
    LR.Key("finder")
    T.eq(ids(R), "dungeons scenarios raidfinder find:1 find:2 find:3 find:121 find:6 group whispers who")
    clean()
end)

T.test("lfg retail: Plunderstorm is there only while the event is on", function()
    local R = load({ plunder = true })
    LR.Key("finder")
    T.truthy(ids(R):find("training plunder", 1, true), ids(R))
    LR.state.trial = true
    LR.Key("finder"); LR.Key("finder")
    T.eq(R.Data.Locked("plunder"), WOWLABS_SUB_REQUIRED)
    clean()
end)

T.test("lfg retail: a page that goes away while it is open gives way", function()
    local R = load()
    LR.Key("finder"); press(R, "keys")
    LR.state.max = 100
    LR.Event("PLAYER_LEVEL_CHANGED", 90, 90)
    on(R, "dungeons")
    clean()
end)

T.test("lfg retail: a count beside a page is drawn, changes by itself and goes", function()
    local R = load()
    local n = 2
    R.Pages.whispers = { badge = function() return n and { text = tostring(n), ink = "pop" } or nil end }
    LR.Key("finder")
    T.eq(row(R, "whispers").value:GetText(), "2")
    n = 3; R.Badge("whispers"); LR.Settle()
    T.eq(row(R, "whispers").value:GetText(), "3")
    n = nil; R.Badge("whispers"); LR.Settle()
    T.eq(row(R, "whispers").value:GetText() or "", "")
    clean()
end)

T.test("lfg retail: opens and closes with the game's own sounds", function()
    local played = {}
    local R, DUI = load()
    local was = DUI.Sound.Play
    DUI.Sound.Play = function(name, kit) played[#played + 1] = name .. ":" .. tostring(kit) end
    LR.Key("finder"); LR.Key("finder")
    DUI.Sound.Play = was
    T.eq(table.concat(played, " "), "open:IG_CHARACTER_INFO_OPEN close:IG_CHARACTER_INFO_CLOSE")
    shut(R)
end)

T.test("lfg retail: swaps to the game's window and back, on the page you were on", function()
    local R, DUI = load()
    LR.Key("finder"); press(R, "quick")
    stub.Key(function() R.frame.swap:Click() end); LR.Settle()
    T.eq(DUI:Get("GroupFinder", "enabled"), false)
    shut(R)
    T.truthy(PVEFrame:IsVisible(), "the game's shows in its place")
    T.truthy(R.swap.link:IsShown(), "with the way back on it")
    LR.Key("dungeons"); LR.Key("dungeons")
    T.falsy(isOpen(R), "its keys are the game's again")
    if not PVEFrame:IsShown() then LR.Key("finder") end
    stub.Key(function() R.swap.link:Click() end); LR.Settle()
    T.truthy(isOpen(R)); T.falsy(PVEFrame:IsVisible())
    clean()
end)

T.test("lfg retail: off, nothing is made and the game's window is untouched", function()
    local R, DUI = load({ enabled = false })
    T.isnil(R.frame); T.isnil(R.swap)
    LR.Key("finder")
    T.truthy(PVEFrame:IsVisible())
    T.eq(PVEFrame:GetParent(), UIParent)
    T.isnil(R.frame)
    DUI:Set("GroupFinder", "enabled", true); LR.Settle()
    T.truthy(isOpen(R), "switched on, it takes over at once")
    clean()
end)

T.test("lfg retail: every profile opens it, new or years old, until you switch back", function()
    local R = load({ saved = false })
    LR.Key("finder")
    T.truthy(isOpen(R), "a new profile")
    clean()
    -- A profile from 3.1, which had other settings of this window but never this one.
    local world = LR.world({ saved = false })
    local function old(finder)
        return function()
            world()
            DaylightUIDB = { profileKeys = {}, profileData = { ["DPS/Tank"] = { steps = { a = true }, modules = { GroupFinder = finder } } } }
        end
    end
    local DUI = stub.Load({ game = "retail", before = old({ scale = 0.85 }) })
    LR.Settle(); LR.Key("finder")
    T.truthy(isOpen(DUI.Lfg.Retail), "an existing one"); T.eq(DUI:Get("GroupFinder", "scale"), 0.85)
    clean()
    DUI = stub.Load({ game = "retail", before = old({ enabled = false }) })
    LR.Settle(); LR.Key("finder")
    T.isnil(DUI.Lfg.Retail.frame, "your own switch back to the game's stays")
    clean()
end)

T.test("lfg retail: what works here is in the options, Forever's own rows aren't", function()
    local R, DUI = load()
    local seen = {}
    for _, group in ipairs(DUI.Lfg.OPTIONS.pages[1].groups) do
        for _, item in ipairs(group.items) do if item.key and not (item.hidden and item.hidden(function(key) return DUI:Get("GroupFinder", key) end)) then seen[#seen + 1] = item.key end end
    end
    T.eq(table.concat(seen, " "):match("^enabled scale showNotes marks whisperLog"), "enabled scale showNotes marks whisperLog")
    T.truthy(table.concat(seen, " "):find("frameStyle", 1, true), "its look too")
    for _, key in ipairs({ "activitySort", "soloSort", "allLevels" }) do T.falsy(table.concat(seen, " "):find(key, 1, true), key) end
    -- The icon beside the X opens them, and the search finds them.
    LR.Key("finder"); LR.Settle(12)
    stub.Key(function() R.frame.gear:Click() end); LR.Settle(12)
    T.truthy(DaylightUIOptions:IsShown()); T.eq(DUI.OptionsPanel.Current and DUI.OptionsPanel.Current() or "windows", "windows")
    clean()
end)

T.test("lfg forever: none of retail's window starts", function()
    local DUI = stub.Load({ before = require("lfgworld").world() })
    T.isnil(next(DUI.Lfg.Retail), "the files stop at their top")
    T.eq(DUI:Get("GroupFinder", "enabled"), true)
    clean()
end)

T.test("lfg retail: a listing alone is not a group", function()
    local R = load({ listed = true })
    T.truthy(IsInGroup(), "the game says so")
    T.falsy(R.Data.Grouped())
    LR.state.members = 3
    T.truthy(R.Data.Grouped())
end)

T.test("lfg retail: the window fits a small screen and keeps the rail's width", function()
    local w = UIParent:GetWidth()
    local R = load()
    LR.Key("finder")
    T.truthy(R.frame:GetWidth() <= math.max(R.MIN_W, UIParent:GetWidth()), "never wider than the screen")
    T.eq(R.rail:GetWidth(), 206)
    T.eq(row(R, "dungeons"):GetHeight(), 31)
    T.eq(UIParent:GetWidth(), w)
    clean()
end)

T.test("lfg retail: a size of your own is kept, and a reset brings back the full width", function()
    local R = load()
    LR.Key("finder")
    local full = R.frame:GetWidth()
    DaylightUI.Lfg.module.db.sizes = { all = { 1050, 620 } }
    LR.Key("finder"); LR.Key("finder")
    T.eq(R.frame:GetWidth(), 1050)
    R.ResetSpot(); LR.Settle()
    T.eq(R.frame:GetWidth(), full)
    clean()
end)

-- The rail itself is every window's (Windows/Parts.lua).
for _, game in ipairs({ "forever", "retail" }) do
    T.test("rail (" .. game .. "): rows come, go and keep the pick, and a dim one can't be pressed", function()
        local DUI = stub.Load({ game = game })
        local f = DUI.Win.New({ name = "DaylightUIRailTest", w = 600, h = 500 })
        local got
        local r = DUI.Win.Rail(f, { onPick = function(id) got = id end })
        r.Set({ { head = "One" }, { id = "a", text = "A", icon = 1 }, { id = "b", text = "B", icon = 2, dim = true, tip = "No." } })
        r.Pick("a")
        r.rows.b:Click(); T.isnil(got)
        r.rows.a:Click(); T.isnil(got, "the picked one does nothing")
        T.truthy(r.rows.a.pick:IsShown())
        local a = r.rows.a
        r.Set({ { head = "One" }, { id = "c", text = "C", icon = 3 }, { id = "a", text = "A", icon = 1 } })
        T.eq(r.rows.a, a, "the same row, moved down")
        T.truthy(a.pick:IsShown()); T.isnil(r.rows.b)
        r.rows.c:Click(); T.eq(got, "c")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("lfg retail: in the new player tutorial the game's own window opens, so its arrows point at something", function()
    local R = load({ starter = true })
    LR.Key("finder")
    shut(R)
    T.truthy(PVEFrame:IsVisible())
    LR.Key("finder")
    LR.state.starter = false
    LR.Settle()
    LR.Key("finder"); on(R, "dungeons", "the tutorial done")
    T.falsy(PVEFrame:IsVisible())
    clean()
end)

T.test("lfg retail: premade groups are marked New until the player has seen them", function()
    local R = load({ fresh = true })
    LR.Key("finder")
    T.truthy(row(R, "find:2").value:GetText() ~= "", "marked")
    T.eq(row(R, "find:2").spec.tip, LFG_LIST_TUTORIAL_ALERT)
    press(R, "find:3")
    T.eq(row(R, "find:2").value:GetText() or "", "", "any of them counts")
    T.isnil(row(R, "find:2").spec.tip)
    T.truthy(LR.state.seen[3], "and the game knows it too")
    clean()
end)

T.test("lfg retail window: your spec's icon follows a spec change", function()
    local R, DUI = load()
    LR.Key("dungeons")
    local was = DUI.Style.ClassIcon
    DUI.Style.ClassIcon = function() return 4242, 0, 1, 0, 1, true end
    DUI.Fire("PlayerSpec", "Player-somebody-else")
    T.truthy(R.frame.portrait:GetTexture() ~= 4242, "somebody else's spec")
    DUI.Fire("PlayerSpec", UnitGUID("player"))
    DUI.Style.ClassIcon = was
    T.eq(R.frame.portrait:GetTexture(), 4242, "the window's portrait")
    T.eq(R.rail.rows.group.icon:GetTexture(), 4242, "and My group's row")
end)
