local stub = require("stub")
local LW = require("lfgworld")

-- The group finder's Whispers tab (Lfg/Whispers.lua): every whisper you got this
-- session, newest first, each as a Find a group row with Location, Invite and Remove.

local function load(spec)
    spec = spec or {}
    local world = LW.world(spec)
    stub.Load({ before = function()
        world()
        stub.units.player = { name = "Me", class = "SHAMAN", isPlayer = true }
    end })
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

-- Who whispers: guid -> class and level, as GetPlayerInfoByGUID answers. Counts every
-- call; a secret guid answers secrets, as the client's (it takes secret arguments).
local PEOPLE = {
    ["Player-1-0001"] = { class = "WARRIOR", level = 15 },
    ["Player-1-0002"] = { class = "MAGE", level = 22 },
    ["Player-1-0003"] = { class = "PRIEST", level = 19 },
    ["Player-1-0004"] = { class = "SHAMAN", level = 16 },
}
local function people()
    local rec = { calls = 0 }
    _G.GetPlayerInfoByGUID = function(g)
        rec.calls = rec.calls + 1
        local secret = issecretvalue(g)
        local p = PEOPLE[secret and stub.Plain(g) or g]
        if not p then return nil end
        local function v(x) return secret and stub.Secret(x) or x end
        return v(p.class), v(p.class), v("Human"), v("Human"), v(2), v(""), v(""), v(p.level)
    end
    return rec
end

-- CHAT_MSG_WHISPER as the client sends it: text, sender ... arg11 line id, arg12 guid.
local lineID = 0
local function whisper(text, name, guid)
    lineID = lineID + 1
    stub.FireEvent("CHAT_MSG_WHISPER", text, name, "", "", name, "", 0, 0, "", 0, lineID, guid or "")
end

local function rows(ns)
    local out = {}
    local page = ns.Whispers.page
    for _, b in ipairs(page and page.stack.used or {}) do
        if b:IsShown() and b.spec and b.spec.kind == "whisper" then out[#out + 1] = b end
    end
    return out
end

-- A row's button by what it does ("location", "invite", "remove"), or nil when the
-- row doesn't offer it.
local function button(row, id)
    for i, a in ipairs(row.spec.actions or {}) do
        if a.id == id then
            local b = row.actions[i]
            return (b and b:IsShown()) and b or nil
        end
    end
end

local function bare(s) return ((s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function color(fs) local r, g, b = fs:GetTextColor(); return { r, g, b } end
local function ends(path, file) return type(path) == "string" and path:sub(-#file) == file end
local function size(fs) return select(2, fs:GetFont()) end

-- GameTooltip's lines, as text.
local function recordTips()
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local tip = GameTooltip
    tip.lines = {}
    tip.AddLine = function(self, t) self.lines[#self.lines + 1] = t end
    tip.AddDoubleLine = function(self, l, r) self.lines[#self.lines + 1] = tostring(l) .. " = " .. tostring(r) end
    -- The client's own SetText takes a secret text (Daylight UI's lines can't).
    tip.SetText = function(self, t) self.lines = { t } end
    return tip
end

local function tipText(tip)
    local out = {}
    for _, l in ipairs(tip.lines) do out[#out + 1] = bare(tostring(stub.Plain(l))) end
    return table.concat(out, "\n")
end

-- Hovers an icon button long enough for its name to show.
local function hover(b)
    stub.MouseEnter(b)
    stub.Advance(DaylightUI.Widgets.ICON_TIP_WAIT + 0.05)
    stub.RunTimers()
end

-- A stand-in for Lfg/Lookup.lua (Location's quiet /who): states by name, a busy flag.
local function fakeLookup(ns)
    local L = { asked = {}, states = {}, busy = false }
    function L.Ask(name)
        if L.busy then return false end
        L.asked[#L.asked + 1] = name
        L.states[name] = { "searching" }
        L.busy = true
        DaylightUI.Fire("LfgLookup", name)
        return true
    end
    function L.State(name)
        local s = L.states[name]
        if s then return s[1], s[2], s[3] end
    end
    function L.Busy() return L.busy end
    -- The game's rule that switches the Who list off is read by the real one.
    L.Off = ns.Lookup and ns.Lookup.Off
    -- The tooltip's words, as Lfg/Lookup.lua words them.
    function L.Tip(name)
        local s = L.states[name]
        local at = s and s[3]
        if type(at) ~= "number" then return "Location", "Look up where this player is now." end
        local min = math.max(1, math.floor((GetTime() - at) / 60))
        return "Location", string.format("Looked up %s ago. Click to look again.", min .. " min")
    end
    function L.Answer(name, state, zone)
        L.states[name] = { state, zone, GetTime() }
        L.busy = false
        DaylightUI.Fire("LfgLookup", name)
    end
    ns.Lookup = L
    return L
end

-- Every string kept in a saved table, for "nothing is saved".
local function holds(t, text, seen)
    seen = seen or {}
    if type(t) ~= "table" or seen[t] then return false end
    seen[t] = true
    for k, v in pairs(t) do
        if type(v) == "string" and v:find(text, 1, true) then return true end
        if type(k) == "string" and k:find(text, 1, true) then return true end
        if holds(v, text, seen) then return true end
    end
    return false
end

-- Task 18: the log

T.test("lfg: a whisper is logged with its sender's class and level", function()
    local ns = load()
    local who = people()
    -- Three at once, in the same frame: all kept, newest first.
    whisper("can heal WC if you still need one", "Mirelle Dawnwhisper", "Player-1-0003")
    whisper("I can tank RFC", "Gorrak Stonefist", "Player-1-0001")
    whisper("lf more dps? 22 mage here", "Tovik Ashmantle", "Player-1-0002")
    local log = ns.Whispers.Log()
    T.eq(#log, 3, "every whisper kept")
    T.eq(log[1].name, "Tovik Ashmantle", "newest first")
    T.eq(log[3].name, "Mirelle Dawnwhisper", "oldest last")
    T.eq(log[1].text, "lf more dps? 22 mage here")
    T.eq(log[1].class, "MAGE", "the class from the sender's guid")
    T.eq(log[1].level, 22, "and the level")
    T.eq(log[2].class, "WARRIOR"); T.eq(log[2].level, 15)
    T.eq(log[1].guid, "Player-1-0002")
    T.eq(who.calls, 3, "asked once per whisper, when it came")
    -- Drawing the list asks again for nothing.
    open(ns)
    tab(ns, "whispers")
    ns.Whispers.Render()
    T.eq(who.calls, 3, "never while drawing")
    -- A sender the client knows nothing about: kept, without class or level.
    whisper("hi", "Stranger", "Player-1-9999")
    T.eq(#ns.Whispers.Log(), 4)
    T.isnil(ns.Whispers.Log()[1].class)
    T.isnil(ns.Whispers.Log()[1].level)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Who and Whispers are made the first time they're shown, not at login.
T.test("lfg: Who and Whispers are built on first show; events before that do nothing; first open in a fight works", function()
    local ns = load()
    people()
    local f = ns.Window.frame
    T.isnil(f.pages.who, "Who not built at login")
    T.isnil(f.pages.whispers, "Whispers not built at login")
    whisper("I can tank RFC", "Gorrak Stonefist", "Player-1-0001")
    for _, e in ipairs({ "WHO_LIST_UPDATE", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" }) do stub.FireEvent(e) end
    DaylightUI.Fire("LfgLookup")
    DaylightUI.Fire("LfgRest")
    frame(5)
    T.isnil(f.pages.who, "still not built")
    T.isnil(f.pages.whispers, "still not built")
    LW.Load()
    frame(5)
    stub.EnterCombat()
    open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "opens in a fight")
    T.isnil(f.pages.whispers, "Whispers waits for its tab")
    tab(ns, "whispers")
    T.truthy(f.pages.whispers and f.pages.whispers:IsShown(), "built on its tab, in the fight")
    T.eq(#rows(ns), 1, "the whisper that came before it was built")
    tab(ns, "who")
    T.truthy(f.pages.who and f.pages.who:IsShown(), "Who built on its tab")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: your own whispers and Battle.net whispers are not logged", function()
    local ns = load()
    people()
    stub.FireEvent("CHAT_MSG_WHISPER_INFORM", "sent by me", "Gorrak Stonefist", "", "", "Gorrak Stonefist", "", 0, 0, "", 0, 900, "Player-1-0001")
    stub.FireEvent("CHAT_MSG_BN_WHISPER", "from bnet", "Friend", "", "", "", "", 0, 0, "", 0, 901, "", 5)
    stub.FireEvent("CHAT_MSG_BN_WHISPER_INFORM", "to bnet", "Friend", "", "", "", "", 0, 0, "", 0, 902, "", 5)
    stub.FireEvent("CHAT_MSG_SAY", "said aloud", "Gorrak Stonefist", "", "", "Gorrak Stonefist", "", 0, 0, "", 0, 903, "Player-1-0001")
    T.eq(#ns.Whispers.Log(), 0, "only whispers to you")
    whisper("to you", "Gorrak Stonefist", "Player-1-0001")
    T.eq(#ns.Whispers.Log(), 1)
end)

T.test("lfg: the log keeps the newest whisperLog and lowering it trims at once", function()
    local ns = load()
    people()
    T.eq(ns.DEFAULTS.whisperLog, 200, "200 by default")
    T.eq(DaylightUI:Get("GroupFinder", "whisperLog"), 200)
    DaylightUI:Set("GroupFinder", "whisperLog", 100)
    for i = 1, 130 do whisper("msg " .. i, "Sender " .. i, "Player-1-0001") end
    local log = ns.Whispers.Log()
    T.eq(#log, 100, "the newest 100")
    T.eq(log[1].text, "msg 130", "newest first")
    T.eq(log[100].text, "msg 31", "the oldest went")
    -- Lowered in a fight: trimmed at once, not after it.
    stub.combat = true
    DaylightUI:Set("GroupFinder", "whisperLog", 50)
    log = ns.Whispers.Log()
    T.eq(#log, 50, "trimmed at once")
    T.eq(log[1].text, "msg 130", "the newest kept")
    T.eq(log[50].text, "msg 81")
    stub.combat = false
    -- Raised: nothing comes back, nothing goes.
    DaylightUI:Set("GroupFinder", "whisperLog", 500)
    T.eq(#ns.Whispers.Log(), 50, "raising removes nothing")
    whisper("msg 131", "Sender 131", "Player-1-0001")
    T.eq(#ns.Whispers.Log(), 51)
    -- Trimmed while the tab shows: the list shows what is kept.
    open(ns)
    tab(ns, "whispers")
    DaylightUI:Set("GroupFinder", "whisperLog", 50)
    frame(5)
    T.eq(#ns.Whispers.Log(), 50)
    T.eq(#rows(ns), 50, "the list follows")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a whisper with a hidden name or text is kept and shown, with no Location or Invite", function()
    local ns = load()
    local who = people()
    local look = fakeLookup(ns)
    whisper("plain before", "Gorrak Stonefist", "Player-1-0001")
    -- Chat lockdown (a dungeon, a battleground): the whisper's text, name and guid read secret.
    stub.WrapSecrets()
    stub.SetRestriction("Chat", true)
    whisper("meet at the stone", "Robb Starkweather", "Player-1-0002")
    stub.SetRestriction("Chat", false)
    whisper("plain after", "Tovik Ashmantle", "Player-1-0003")
    local log = ns.Whispers.Log()
    T.eq(#log, 3, "kept with the others")
    local hidden = log[2]
    T.truthy(issecretvalue(hidden.name), "the name kept as it came")
    T.truthy(issecretvalue(hidden.text), "and the text")
    T.eq(who.calls, 3, "the secret guid asked once too")
    open(ns)
    tab(ns, "whispers")
    local list = rows(ns)
    T.eq(#list, 3, "shown")
    local row = list[2]
    T.eq(stub.Text(row.name), "Robb Starkweather", "the name, shown as it is")
    T.eq(stub.Text(row.sub), "meet at the stone", "the message")
    T.truthy(button(row, "remove"), "Remove still")
    T.isnil(button(row, "invite"), "no Invite for a hidden name")
    T.isnil(button(row, "location"), "no Location for a hidden name")
    T.truthy(button(list[1], "invite") and button(list[1], "location"), "a plain row keeps both")
    -- No menu for a hidden name, nothing asked of the friend list.
    local menus = 0
    local openMenu = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function() menus = menus + 1 end
    row:GetScript("OnClick")(row, "RightButton")
    DaylightUI.Widgets.OpenMenu = openMenu
    T.eq(menus, 0, "no menu")
    -- Hovering it shows the whole message.
    local tip = recordTips()
    stub.MouseEnter(row)
    T.truthy(tipText(tip):find("meet at the stone", 1, true), tipText(tip))
    stub.MouseLeave(row)
    -- Removing it works like any other.
    local rm = button(row, "remove")
    stub.Key(function() rm:Click() end)
    frame(5)
    T.eq(#ns.Whispers.Log(), 2)
    T.eq(ns.Whispers.Log()[2].text, "plain before")
    T.eq(#look.asked, 0, "nothing looked up")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a reload starts empty", function()
    local ns = load()
    people()
    whisper("a secret plan", "Gorrak Stonefist", "Player-1-0001")
    T.eq(#ns.Whispers.Log(), 1)
    T.falsy(holds(DaylightUIDB, "a secret plan"), "never saved")
    T.falsy(holds(_G.DaylightUICharDB, "a secret plan"), "not per character either")
    ns = load()
    T.eq(#ns.Whispers.Log(), 0, "empty after a reload")
    open(ns)
    tab(ns, "whispers")
    T.eq(#rows(ns), 0)
end)

T.test("lfg: the log works with the Chat module off", function()
    local ns = load()
    people()
    T.isnil(DaylightUI.Chat, "the Chat module isn't loaded")
    -- From login, before the window was ever opened.
    T.falsy(ns.Window.frame and ns.Window.frame:IsShown(), "the window is closed")
    whisper("before opening", "Gorrak Stonefist", "Player-1-0001")
    T.eq(#ns.Whispers.Log(), 1, "logged from login")
    open(ns)
    tab(ns, "whispers")
    T.eq(#rows(ns), 1, "listed")
    -- With the game's own window picked, it keeps listening.
    local off = load({ enabled = false })
    whisper("game window picked", "Gorrak Stonefist", "Player-1-0001")
    T.eq(#off.Whispers.Log(), 1, "logged with the game's window too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The Chat module also handles CHAT_MSG_WHISPER (its own window, threads): each
-- whisper is still logged once, lights the tab once and makes one row.
T.test("lfg: with the Chat module loaded each whisper is logged once", function()
    local world = LW.world({})
    stub.Load({ chat = true, before = function()
        world()
        stub.units.player = { name = "Me", class = "SHAMAN", isPlayer = true }
    end })
    local ns = stub.lfg
    people()
    T.truthy(stub.chatModule and stub.chatModule.Chat, "the Chat module is loaded")
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    local f = open(ns)
    local lit = 0
    for _, t in ipairs(f.tabs) do if t.id == "whispers" then t.Glow = function() lit = lit + 1 end end end
    tab(ns, "whispers")
    whisper("lfm deadmines", "Gorrak Stonefist", "Player-1-0001")
    frame(10)
    T.eq(#ns.Whispers.Log(), 1, "logged once")
    T.eq(lit, 1, "the tab lit once")
    T.eq(#rows(ns), 1, "one row")
    whisper("still need a healer?", "Gorrak Stonefist", "Player-1-0001")
    frame(10)
    T.eq(#ns.Whispers.Log(), 2)
    T.eq(lit, 2)
    T.eq(#rows(ns), 2)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Task 19: the tab and its rows

T.test("lfg: the Whispers tab lists each whisper as a Find a group row", function()
    local ns = load()
    people()
    fakeLookup(ns)
    local Style, Hex = DaylightUI.Style, DaylightUI.Win.Parts.Hex
    local f = open(ns)
    -- The fourth tab.
    local ids = {}
    for _, b in ipairs(f.tabs) do ids[#ids + 1] = b.id end
    T.eq(table.concat(ids, ","), "list,find,who,whispers", "after Who")
    local t
    for _, b in ipairs(f.tabs) do if b.id == "whispers" then t = b end end
    T.eq(t.text:GetText(), "Whispers")
    -- Nothing yet.
    tab(ns, "whispers")
    T.eq(ns.Window.page, "whispers")
    local note = ns.Whispers.page.note
    T.truthy(note:IsShown(), "the empty line")
    T.eq(note:GetText(), "No whispers yet.")
    T.eq(size(note), Style.SIZE.body)
    T.rgb(color(note), Style.INK.LABEL)
    whisper("I can tank RFC, just finished my quests", "Gorrak Stonefist", "Player-1-0001")
    stub.Advance(240)
    whisper("lf more dps? 22 mage here, have all spells", "Tovik Ashmantle", "Player-1-0002")
    frame(20)
    T.falsy(note:IsShown(), "no empty line with whispers")
    local list = rows(ns)
    T.eq(#list, 2)
    -- The section: "THIS SESSION 2" with Clear at its right.
    local sec = ns.Whispers.page.stack.pieces[1]
    T.truthy(sec.isSection, "a section heads the list")
    T.truthy(bare(sec.text:GetText()):find("THIS SESSION", 1, true), bare(sec.text:GetText()))
    T.truthy(bare(sec.text:GetText()):find("2", 1, true), "with the count")
    T.truthy(sec.action:IsShown(), "Clear")
    T.eq(sec.action.text:GetText(), "Clear")
    -- The newest first, a Find a group row.
    local row = list[1]
    T.eq(row:GetHeight(), ns.Rows.GROUP, "46 tall")
    T.eq(bare(row.name:GetText()), "Tovik Ashmantle")
    T.truthy(row.name:GetText():find(Hex({ Style.ClassTextColor("MAGE") }), 1, true), "in their class color")
    T.eq(size(row.name), Style.SIZE.head, "15")
    T.eq(select(4, row.name:GetPoint(1)), ns.Rows.LEFT, "8 px in")
    T.eq(row.level:GetText(), "22", "the level beside the name")
    T.eq(size(row.level), Style.SIZE.small)
    T.rgb(color(row.level), Style.INK.LABEL)
    T.eq(row.sub:GetText(), "lf more dps? 22 mage here, have all spells", "the message on line 2")
    T.eq(size(row.sub), Style.SIZE.small)
    T.rgb(color(row.sub), Style.INK.TEXT, "in soft white")
    T.falsy(row.sub:CanWordWrap(), "one line, cut")
    -- The age: 10 tan, left of the buttons.
    T.eq(row.age:GetText(), "just now")
    T.eq(list[2].age:GetText(), "4 min")
    T.eq(size(row.age), Style.SIZE.tiny)
    T.rgb(color(row.age), Style.INK.LABEL)
    -- Three 24 px buttons, 4 apart, the last 8 from the right edge: Location, Invite, Remove.
    local loc, inv, rm = button(row, "location"), button(row, "invite"), button(row, "remove")
    T.truthy(loc and inv and rm, "all three")
    T.truthy(ends(loc.icon:GetTexture(), "ui-data-location.png"), tostring(loc.icon:GetTexture()))
    T.truthy(ends(inv.icon:GetTexture(), "ui-plus.png"))
    T.truthy(ends(rm.icon:GetTexture(), "ui-close.png"))
    for _, b in ipairs({ loc, inv, rm }) do T.eq(b:GetWidth(), ns.Rows.ACTION_W, "24 px") end
    local function x(b) return select(4, b:GetPoint(1)) end
    T.eq(x(rm), -ns.Rows.ACTION_INSET, "Remove 8 from the right")
    T.eq(x(inv), -(ns.Rows.ACTION_INSET + ns.Rows.ACTION_W + 4), "Invite 4 left of it")
    T.eq(x(loc), -(ns.Rows.ACTION_INSET + 2 * (ns.Rows.ACTION_W + 4)), "Location 4 left of that")
    local p, rel, rp, ax = row.age:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(rel, loc); T.eq(rp, "LEFT"); T.eq(ax, -8, "the age 8 left of the buttons")
    -- The message stops before the age; no badge column on these rows.
    T.falsy(row.badges[1]:IsShown(), "no role badges")
    T.truthy(select(4, row.sub:GetPoint(2)) <= -(ns.Rows.ACTION_INSET + 3 * ns.Rows.ACTION_W + 2 * 4 + 8),
        "the message ends left of the buttons")
    -- The one-action rows of Find a group are drawn as before.
    tab(ns, "find")
    for _, b in ipairs(ns.Browse.page.stack.used) do
        if b:IsShown() and b.spec and b.spec.kind == "group" and b.action:IsShown() then
            T.eq(select(4, b.action:GetPoint(1)), -ns.Rows.ACTION_INSET, "one action keeps its spot")
            T.falsy(b.actions and b.actions[2] and b.actions[2]:IsShown(), "and no others")
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A whisper carries its sender's guid, so the marks are asked by guid, the calls the
-- game's own social code asks (SocialQueue.lua: IsFriend, IsGuildMember; Camelot
-- FriendsFrame.lua: a Battle.net account in this game). Each refuses a secret guid.
local function withGuidMarks(spec, fn)
    local FL = _G.C_FriendList
    local was = { IsInGuild = _G.IsInGuild, IsGuildMember = _G.IsGuildMember, IsFriend = FL.IsFriend,
        IsLegacy = FL.IsLegacyFriendSystemEnabled, BN = _G.C_BattleNet, GetFriendInfo = FL.GetFriendInfo,
        C_GuildInfo = _G.C_GuildInfo }
    local calls = 0
    local function plainGuid(g)
        if type(g) ~= "string" or issecretvalue(g) then error("bad argument: a guid must be a plain string", 3) end
        calls = calls + 1
    end
    _G.IsInGuild = function() return true end
    _G.IsGuildMember = function(g) plainGuid(g); return (spec.guild or {})[g] == true end
    FL.IsFriend = function(g) plainGuid(g); return (spec.friends or {})[g] == true end
    FL.IsLegacyFriendSystemEnabled = function() return true end
    -- No name is anyone's: a mark can only come from the guid.
    FL.GetFriendInfo = function() return nil end
    _G.C_GuildInfo = setmetatable({ MemberExistsByName = function() return false end, GuildRoster = function() end },
        { __index = was.C_GuildInfo })
    _G.C_BattleNet = setmetatable({ GetGameAccountInfoByGUID = function(g)
        plainGuid(g)
        return (spec.bnet or {})[g]
    end }, { __index = was.BN })
    stub.lfg.Order.Forget()
    local ok, err = pcall(fn, function() return calls end)
    _G.IsInGuild, _G.IsGuildMember, _G.C_BattleNet, _G.C_GuildInfo = was.IsInGuild, was.IsGuildMember, was.BN, was.C_GuildInfo
    FL.IsFriend, FL.IsLegacyFriendSystemEnabled, FL.GetFriendInfo = was.IsFriend, was.IsLegacy, was.GetFriendInfo
    stub.lfg.Order.Forget()
    if not ok then error(err, 0) end
end

T.test("lfg: a whisper's marks are asked by its guid", function()
    local ns = load()
    people()
    local wow = { clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, characterName = "Sela" }
    local elsewhere = { clientProgram = "WoW", wowProjectID = (WOW_PROJECT_ID or 18) + 1, characterName = "Robb" }
    withGuidMarks({ guild = { ["Player-1-0001"] = true }, friends = { ["Player-1-0003"] = true },
        bnet = { ["Player-1-0004"] = wow, ["Player-1-0002"] = elsewhere } }, function(calls)
        whisper("can tank", "Gorrak Stonefist", "Player-1-0001")
        whisper("can heal", "Mirelle Dawnwhisper", "Player-1-0003")
        whisper("bnet", "Sela Brightwater", "Player-1-0004")
        whisper("other game", "Robb Starkweather", "Player-1-0002")
        stub.WrapSecrets()
        stub.SetRestriction("Chat", true)
        whisper("hidden", "Gorrak Stonefist", "Player-1-0001")
        stub.SetRestriction("Chat", false)
        open(ns)
        tab(ns, "whispers")
        local list = rows(ns)
        T.eq(#list, 5)
        local hidden, robb, sela, mirelle, gorrak = list[1], list[2], list[3], list[4], list[5]
        local function marked(b, file) return b.mark and b.mark:IsShown() and ends(b.mark.icon:GetTexture(), file) end
        T.truthy(marked(gorrak, "ui-guild.png"), "a guild member, by guid")
        T.truthy(marked(mirelle, "ui-friend.png"), "a friend, by guid")
        T.truthy(marked(sela, "ui-friend.png"), "a Battle.net friend's character in this game")
        T.falsy(robb.mark and robb.mark:IsShown(), "a Battle.net friend in another game isn't marked")
        T.falsy(hidden.mark and hidden.mark:IsShown(), "a hidden guid is never asked about")
        T.truthy(calls() > 0)
        T.eq(gorrak.spec.markTip, ns.Order.Word("guild"), "its word on hover")
        T.eq(select(4, gorrak.name:GetPoint(1)), ns.Rows.LEFT + ns.Rows.MARK + ns.Rows.MARK_GAP, "the name after the mark")
        -- Marks switched off: none, and nothing asked.
        DaylightUI:Set("GroupFinder", "marks", false)
        frame(5)
        local before = calls()
        ns.Whispers.Render()
        for _, b in ipairs(rows(ns)) do T.falsy(b.mark and b.mark:IsShown(), "no marks when off") end
        T.eq(calls(), before, "no friend or guild call while marks are off")
    end)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: Remove takes one row out; Clear empties the list and shows No whispers yet.", function()
    local ns = load()
    people()
    open(ns)
    tab(ns, "whispers")
    whisper("same words", "Gorrak Stonefist", "Player-1-0001")   -- A
    whisper("second", "Tovik Ashmantle", "Player-1-0002")        -- B
    whisper("same words", "Gorrak Stonefist", "Player-1-0001")   -- C: the same sender and words as A
    frame(5)
    local log = ns.Whispers.Log()
    local a, b, c = log[3], log[2], log[1]
    -- Remove B, then a whisper arrives before anything redraws, then remove A (not C).
    local function rowOfEntry(e)
        for _, r in ipairs(rows(ns)) do if r.spec.entry == e then return r end end
    end
    local rm = button(rowOfEntry(b), "remove")
    stub.Key(function() rm:Click() end)
    whisper("arrived meanwhile", "Sela Brightwater", "Player-1-0004")
    rm = button(rowOfEntry(a), "remove")
    stub.Key(function() rm:Click() end)
    frame(10)
    log = ns.Whispers.Log()
    T.eq(#log, 2, "two left")
    T.eq(log[1].text, "arrived meanwhile")
    T.truthy(log[2] == c, "the later of the two same whispers stays")
    T.eq(#rows(ns), 2, "the list shows what is left")
    -- Removing an entry already gone does nothing.
    ns.Whispers.Remove(b)
    T.eq(#ns.Whispers.Log(), 2)
    -- Clear: empty, and the empty line.
    local sec = ns.Whispers.page.stack.pieces[1]
    stub.Key(function() sec.action:Click() end)
    frame(10)
    T.eq(#ns.Whispers.Log(), 0, "emptied")
    T.eq(#rows(ns), 0, "no rows")
    T.truthy(ns.Whispers.page.note:IsShown())
    T.eq(ns.Whispers.page.note:GetText(), "No whispers yet.")
    -- Logging goes on after a Clear.
    whisper("after clear", "Gorrak Stonefist", "Player-1-0001")
    frame(5)
    T.eq(#rows(ns), 1)
    T.falsy(ns.Whispers.page.note:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: Invite invites a readable name, rests with Ask to Join's 2 s, and is dimmed when the game would refuse it", function()
    local ns = load()
    people()
    local sent = {}
    _G.C_ChatInfo = _G.C_ChatInfo or {}
    C_ChatInfo.SendChatMessage = function(text, kind, lang, target) sent[#sent + 1] = text end
    open(ns)
    tab(ns, "whispers")
    whisper("inv pls", "Gorrak Stonefist", "Player-1-0001")
    whisper("me too", "Tovik Ashmantle", "Player-1-0002")
    frame(5)
    local list = rows(ns)
    local tovik, gorrak = button(list[1], "invite"), button(list[2], "invite")
    T.falsy(tovik.off, "alone: Invite can be used")
    stub.Key(function() tovik:Click() end)
    T.eq(#LW.Calls("InviteUnit"), 1, "invited")
    T.eq(LW.Calls("InviteUnit")[1][1], "Tovik Ashmantle")
    T.eq(#sent, 0, "no whisper goes with it")
    -- A second click right away waits out the shared rest.
    stub.Key(function() gorrak:Click() end)
    T.eq(#LW.Calls("InviteUnit"), 1, "rests 2 s")
    T.truthy(ns.Say.Rest() > 0, "the rest Ask to Join uses")
    stub.Advance(ns.Say.REST + 0.1)
    frame(2)   -- the rest's one timer lights it again
    gorrak = button(rows(ns)[2], "invite")
    stub.Key(function() gorrak:Click() end)
    T.eq(#LW.Calls("InviteUnit"), 2, "then it invites")
    -- An Ask to Join just sent rests this one too.
    stub.Advance(ns.Say.REST + 0.1)
    frame(2)
    T.truthy(ns.Say.Rested(), "an Ask to Join went out")
    frame(1)
    tovik = button(rows(ns)[1], "invite")
    stub.Key(function() tovik:Click() end)
    T.eq(#LW.Calls("InviteUnit"), 2, "Invite waits for it")
    -- In a group, not leading: the game would refuse, so Invite is dimmed and does nothing.
    stub.Advance(ns.Say.REST + 0.1)
    frame(2)
    LW.Group(3, false)
    frame(5)
    list = rows(ns)
    tovik = button(list[1], "invite")
    T.truthy(tovik.off, "dimmed")
    stub.Key(function() tovik:Click() end)
    T.eq(#LW.Calls("InviteUnit"), 2, "nothing sent")
    -- Leading again: back on.
    LW.Group(3, true)
    frame(5)
    T.falsy(button(rows(ns)[1], "invite").off, "on again for the leader")
    -- Yourself: dimmed.
    whisper("talking to myself", "Me", "Player-1-0004")
    frame(5)
    T.truthy(button(rows(ns)[1], "invite").off, "no invite to yourself")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- LFG Forever grays its links while the rest lasts. Here Invite (Whispers and Find a
-- group) and Ask to Join are dimmed, and one timer lights them again: no ticker, nothing
-- per frame.
T.test("lfg: during the 2 s rest Invite and Ask to Join are dimmed, one timer lights them again", function()
    local ns = load()
    people()
    _G.C_ChatInfo = _G.C_ChatInfo or {}
    C_ChatInfo.SendChatMessage = function() end
    open(ns)
    tab(ns, "find")
    tab(ns, "whispers")
    whisper("inv pls", "Gorrak Stonefist", "Player-1-0001")
    frame(5)
    local function askButtons()
        local out = {}
        for _, b in ipairs(ns.Browse.page.stack.used) do
            if b:IsShown() and b.spec and b.spec.kind == "group" and b.spec.action and not b.spec.action.done then
                out[#out + 1] = b.action
            end
        end
        return out
    end
    local tickers = #stub.tickers
    local inv = button(rows(ns)[1], "invite")
    T.falsy(inv.off)
    stub.Key(function() inv:Click() end)
    T.eq(#LW.Calls("InviteUnit"), 1)
    frame(1)
    T.truthy(button(rows(ns)[1], "invite").off, "Invite dimmed while resting")
    tab(ns, "find")
    local asks = askButtons()
    T.truthy(#asks > 0, "Find a group has rows to ask")
    for _, b in ipairs(asks) do T.truthy(b.off, "Ask to Join / Invite dimmed while resting") end
    T.eq(#stub.tickers, tickers, "no ticker")
    stub.Advance(ns.Say.REST + 0.05)
    frame(2)
    for _, b in ipairs(askButtons()) do T.falsy(b.off, "lit again once the rest is over") end
    tab(ns, "whispers")
    T.falsy(button(rows(ns)[1], "invite").off, "Invite lit again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: hovering a row shows the whole message, cut at 1000 bytes with the game's CONTINUED", function()
    local ns = load()
    people()
    _G.CONTINUED = "(Continued)"
    open(ns)
    tab(ns, "whispers")
    local long = string.rep("abcdefghij", 150)   -- 1500 bytes
    whisper(long, "Gorrak Stonefist", "Player-1-0001")
    whisper("short and sweet", "Tovik Ashmantle", "Player-1-0002")
    -- A long one with a two-byte letter across the cut: the letter stays whole.
    local accent = string.rep("a", 999) .. "é" .. string.rep("b", 50)
    whisper(accent, "Sela Brightwater", "Player-1-0004")
    frame(5)
    local list = rows(ns)
    local tip = recordTips()
    stub.MouseEnter(list[2])
    local text = tipText(tip)
    T.truthy(text:find("short and sweet", 1, true), "the whole short message: " .. text)
    T.falsy(text:find("(Continued)", 1, true), "not cut")
    stub.MouseLeave(list[2])
    tip = recordTips()
    stub.MouseEnter(list[3])
    text = tipText(tip)
    T.truthy(text:find(long:sub(1, 1000) .. "(Continued)", 1, true), "the first 1000 bytes, then the game's word")
    T.falsy(text:find(long:sub(1, 1001), 1, true), "nothing past 1000")
    stub.MouseLeave(list[3])
    tip = recordTips()
    stub.MouseEnter(list[1])
    text = tipText(tip)
    T.truthy(text:find(string.rep("a", 999) .. "(Continued)", 1, true), "cut before the letter, never inside it")
    stub.MouseLeave(list[1])
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- LFG Forever opens the game's player menu on a whisper row; Daylight UI builds its own
-- (W.OpenMenu) with what its other player menus offer (Social's recent allies): Whisper,
-- Invite, Add friend, Ignore, Report, Copy character name.
T.test("lfg: right-click offers Whisper, Invite, Add friend, Ignore, Report and Copy name", function()
    local ns = load()
    people()
    open(ns)
    tab(ns, "whispers")
    whisper("hi", "Gorrak Stonefist", "Player-1-0001")
    frame(5)
    local got
    local openMenu = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(owner, keys, values, current, onPick, width, opts)
        got = { keys = keys, values = values, onPick = onPick, opts = opts }
    end
    local SD = DaylightUI.Social.Data
    local did = {}
    local was = { AddFriend = SD.AddFriend, Ignore = SD.Ignore, CopyName = SD.CopyName }
    for k in pairs(was) do SD[k] = function(name) did[#did + 1] = k .. ":" .. tostring(name) end end
    local row = rows(ns)[1]
    row:GetScript("OnClick")(row, "RightButton")
    T.truthy(got, "a menu")
    T.eq(table.concat(got.keys, ","), "whisper,invite,friend,ignore,report,copy")
    T.truthy(got.opts and got.opts.atCursor, "at the cursor")
    for _, k in ipairs(got.keys) do T.truthy(type(got.values[k]) == "string" and got.values[k] ~= "", k .. " has a word") end
    got.onPick("invite")
    T.eq(#LW.Calls("InviteUnit"), 1, "Invite from the menu")
    got.onPick("whisper")
    got.onPick("friend")
    got.onPick("ignore")
    got.onPick("copy")
    T.eq(table.concat(did, ","), "AddFriend:Gorrak Stonefist,Ignore:Gorrak Stonefist,CopyName:Gorrak Stonefist")
    -- Not leading a group: no Invite.
    LW.Group(3, false)
    frame(5)
    got = nil
    row = rows(ns)[1]
    row:GetScript("OnClick")(row, "RightButton")
    T.eq(table.concat(got.keys, ","), "whisper,friend,ignore,report,copy", "no Invite when the game would refuse it")
    -- Already a friend (by guid): no Add friend.
    local FL = C_FriendList
    local isFriend, legacy = FL.IsFriend, FL.IsLegacyFriendSystemEnabled
    FL.IsFriend = function(g) return g == "Player-1-0001" end
    FL.IsLegacyFriendSystemEnabled = function() return true end
    ns.Order.Forget()
    got = nil
    row:GetScript("OnClick")(row, "RightButton")
    T.eq(table.concat(got.keys, ","), "whisper,ignore,report,copy", "a friend already: no Add friend")
    FL.IsFriend, FL.IsLegacyFriendSystemEnabled = isFriend, legacy
    for k, fn in pairs(was) do SD[k] = fn end
    DaylightUI.Widgets.OpenMenu = openMenu
    -- A left click does nothing.
    row:GetScript("OnClick")(row, "LeftButton")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a controller reaches every row's three buttons", function()
    local ns = load()
    people()
    fakeLookup(ns)
    open(ns)
    tab(ns, "whispers")
    whisper("one", "Gorrak Stonefist", "Player-1-0001")
    whisper("two", "Tovik Ashmantle", "Player-1-0002")
    frame(5)
    local removed = 0
    for _, row in ipairs(rows(ns)) do
        for _, id in ipairs({ "location", "invite", "remove" }) do
            local b = button(row, id)
            T.truthy(b, id)
            -- The D-pad stops on every shown Button by itself.
            T.eq(b:GetObjectType(), "Button", id)
            T.truthy(b:IsVisible() and b:IsMouseEnabled(), id .. ": a stop")
            T.eq(b:GetParent(), row, id .. ": inside the row")
        end
    end
    -- A presses each.
    local row = rows(ns)[1]
    stub.Key(function() button(row, "location"):Click() end)
    T.eq(#ns.Lookup.asked, 1, "A on Location looks up")
    stub.Key(function() button(row, "invite"):Click() end)
    T.eq(#LW.Calls("InviteUnit"), 1, "A on Invite invites")
    stub.Key(function() button(row, "remove"):Click() end)
    frame(5)
    T.eq(#ns.Whispers.Log(), 1, "A on Remove removes")
    -- Clear is among the page's pieces.
    local found = false
    for _, p in ipairs(ns.Whispers.Pieces(ns.Whispers.page)) do
        if p == ns.Whispers.page.stack.pieces[1].action then found = true end
    end
    T.truthy(found, "Clear can be reached")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a new whisper while the tab shows eases its row in", function()
    local ns = load()
    people()
    open(ns)
    tab(ns, "whispers")
    whisper("first", "Gorrak Stonefist", "Player-1-0001")
    whisper("second", "Tovik Ashmantle", "Player-1-0002")
    frame(30)
    local old = rows(ns)[1]
    T.eq(old.spec.entry.text, "second")
    local y0 = -select(5, old:GetPoint(1))
    whisper("third", "Sela Brightwater", "Player-1-0004")
    local list = rows(ns)
    local new = list[1]
    T.eq(new.spec.entry.text, "third", "the newest on top")
    T.eq(new:GetAlpha(), 0, "the new row waits its turn")
    T.truthy(DaylightUI.Win.Feel.Moving(new), "and lifts in")
    -- The list's rows are pooled in order: "second" is now drawn by the next row down.
    old = list[2]
    T.eq(old.spec.entry.text, "second", "the row below")
    T.eq(-select(5, old:GetPoint(1)), y0, "starting where it was")
    frame(3)
    local y = -select(5, old:GetPoint(1))
    T.truthy(y > y0 and y < old.stackY, "gliding down: " .. y)
    frame(40)
    T.eq(-select(5, old:GetPoint(1)), old.stackY, "settled")
    T.near(new:GetAlpha(), 1, 0.01, "shown")
    -- Not showing: nothing drawn until the tab opens.
    tab(ns, "find")
    whisper("fourth", "Gorrak Stonefist", "Player-1-0001")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Task 21: the tab lights on each whisper (the light itself is W.Tab's Glow)

T.test("lfg: each whisper lights the Whispers tab once, also while it shows", function()
    local ns = load()
    people()
    -- Before the window exists: nothing to light, no error.
    whisper("early", "Gorrak Stonefist", "Player-1-0001")
    local f = open(ns)
    local t
    for _, b in ipairs(f.tabs) do if b.id == "whispers" then t = b end end
    local lit = 0
    t.Glow = function() lit = lit + 1 end
    tab(ns, "find")
    whisper("one", "Gorrak Stonefist", "Player-1-0001")
    whisper("two", "Tovik Ashmantle", "Player-1-0002")
    T.eq(lit, 2, "once per whisper")
    tab(ns, "whispers")
    whisper("three", "Sela Brightwater", "Player-1-0004")
    T.eq(lit, 3, "also while the tab shows")
    stub.WrapSecrets()
    stub.SetRestriction("Chat", true)
    whisper("hidden", "Robb Starkweather", "Player-1-0002")
    stub.SetRestriction("Chat", false)
    T.eq(lit, 4, "a hidden one too")
    -- Closed: each whisper still calls the tab's Glow. This counts the calls only; what the
    -- light itself does is W.Tab's (tests/test_lag.lua checks it leaves nothing running).
    ns.Window.Close()
    frame(20)
    whisper("closed", "Gorrak Stonefist", "Player-1-0001")
    T.eq(lit, 5)
    -- Not for anything else.
    stub.FireEvent("CHAT_MSG_WHISPER_INFORM", "out", "Gorrak Stonefist", "", "", "", "", 0, 0, "", 0, 999, "Player-1-0001")
    T.eq(lit, 5)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Location, as the row draws it (the lookup itself is Lfg/Lookup.lua's)

T.test("lfg: a Whispers row draws Location's states: zone, Searching..., Not found", function()
    local ns = load()
    people()
    local look = fakeLookup(ns)
    local Style = DaylightUI.Style
    open(ns)
    tab(ns, "whispers")
    whisper("one", "Gorrak Stonefist", "Player-1-0001")
    whisper("two", "Tovik Ashmantle", "Player-1-0002")
    frame(5)
    local function rowFor(name)
        for _, r in ipairs(rows(ns)) do if r.spec.entry.name == name then return r end end
    end
    local gorrak = rowFor("Gorrak Stonefist")
    T.falsy(gorrak.where and gorrak.where:IsShown(), "nothing after the level before asking")
    -- Its tooltip before any answer.
    local tip = recordTips()
    hover(button(gorrak, "location"))
    local text = tipText(tip)
    T.truthy(text:find("Location", 1, true), text)
    T.truthy(text:find("Look up where this player is now.", 1, true), text)
    stub.MouseLeave(button(gorrak, "location"))
    -- Clicked: asked with the name as it came, "Searching..." in tan, every Location off.
    stub.Key(function() button(gorrak, "location"):Click() end)
    frame(3)
    T.eq(look.asked[1], "Gorrak Stonefist")
    gorrak = rowFor("Gorrak Stonefist")
    T.truthy(gorrak.where:IsShown())
    T.eq(gorrak.where:GetText(), "Searching...")
    T.eq(size(gorrak.where), Style.SIZE.small)
    T.rgb(color(gorrak.where), Style.INK.LABEL)
    for _, r in ipairs(rows(ns)) do T.truthy(button(r, "location").off, "one lookup at a time") end
    -- No tooltip on a disabled Location.
    tip = recordTips()
    hover(button(rowFor("Tovik Ashmantle"), "location"))
    T.eq(#tip.lines, 0, "no tooltip while off")
    stub.MouseLeave(button(rowFor("Tovik Ashmantle"), "location"))
    -- Found: the zone after its icon, in soft white.
    look.Answer("Gorrak Stonefist", "found", "Orgrimmar")
    frame(3)
    gorrak = rowFor("Gorrak Stonefist")
    T.eq(gorrak.where:GetText(), "Orgrimmar")
    T.rgb(color(gorrak.where), Style.INK.TEXT)
    T.truthy(gorrak.whereIcon:IsShown() and ends(gorrak.whereIcon:GetTexture(), "ui-data-location.png"), "the location icon")
    T.eq(gorrak.whereIcon:GetWidth(), 12)
    for _, r in ipairs(rows(ns)) do T.falsy(button(r, "location").off, "Location back on") end
    -- Its tooltip says how long ago, in minutes, at least 1.
    tip = recordTips()
    hover(button(gorrak, "location"))
    T.truthy(tipText(tip):find("Looked up 1 min ago. Click to look again.", 1, true), tipText(tip))
    stub.MouseLeave(button(gorrak, "location"))
    stub.Advance(300)
    tip = recordTips()
    hover(button(gorrak, "location"))
    T.truthy(tipText(tip):find("Looked up 5 min ago.", 1, true), tipText(tip))
    stub.MouseLeave(button(gorrak, "location"))
    -- Not found: in the off color, no icon.
    stub.Key(function() button(rowFor("Tovik Ashmantle"), "location"):Click() end)
    look.Answer("Tovik Ashmantle", "notfound")
    frame(3)
    local tovik = rowFor("Tovik Ashmantle")
    T.eq(tovik.where:GetText(), "Not found")
    T.rgb(color(tovik.where), Style.INK.OFF)
    T.falsy(tovik.whereIcon:IsShown(), "no icon")
    -- Every row from the same sender shows the answer.
    whisper("three", "Gorrak Stonefist", "Player-1-0001")
    frame(5)
    for _, r in ipairs(rows(ns)) do
        if r.spec.entry.name == "Gorrak Stonefist" then T.eq(r.where:GetText(), "Orgrimmar", "each of their rows") end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a Whispers row has no Location while the game switches the Who list off, or without the lookup", function()
    local ns = load()
    people()
    fakeLookup(ns)
    local was = { rules = _G.C_GameRules, enum = Enum.GameRule }
    Enum.GameRule = Enum.GameRule or { IngameWhoListDisabled = 61 }
    local off = true
    _G.C_GameRules = { IsGameRuleActive = function(rule)
        if issecretvalue(rule) then error("secret") end
        return off and rule == Enum.GameRule.IngameWhoListDisabled
    end }
    open(ns)
    tab(ns, "whispers")
    whisper("hi", "Gorrak Stonefist", "Player-1-0001")
    frame(5)
    local row = rows(ns)[1]
    T.isnil(button(row, "location"), "no Location")
    T.truthy(button(row, "invite") and button(row, "remove"), "the others stay")
    T.eq(select(4, button(row, "invite"):GetPoint(1)), -(ns.Rows.ACTION_INSET + ns.Rows.ACTION_W + 4), "Invite keeps its spot")
    off = false
    ns.Whispers.Render()
    T.truthy(button(rows(ns)[1], "location"), "back when the rule is off")
    -- The lookup not there (Lfg/Lookup.lua not loaded): no Location, no error.
    ns.Lookup = nil
    ns.Whispers.Render()
    T.isnil(button(rows(ns)[1], "location"), "no Location without the lookup")
    _G.C_GameRules, Enum.GameRule = was.rules, was.enum
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The options row

T.test("lfg: the options page sets how many whispers are kept", function()
    local ns = load()
    local item
    for _, g in ipairs(ns.OPTIONS.pages[1].groups) do
        for _, it in ipairs(g.items) do if it.key == "whisperLog" then item = it end end
    end
    T.truthy(item, "a row for it")
    T.eq(item.type, "slider")
    T.eq(item.label, "Whispers kept")
    T.eq(item.min, 50); T.eq(item.max, 500); T.eq(item.step, 50)
    T.eq(type(item.desc), "string", "a description")
    T.truthy(type(item.search) == "string" and item.search:find("whisper", 1, true) and item.search:find("log", 1, true),
        "found by whisper and log")
    local found = false
    for _, hit in ipairs(DaylightUI.Options.Search("whispers kept")) do if hit.item.key == "whisperLog" then found = true end end
    T.truthy(found, "the options search finds it")
    T.eq(ns.DEFAULTS.whisperLog, 200)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Report as the game's player menu does on a chat name (UnitPopupMenuFriend: Report Chat
-- while the whisper's chat line is still there, by the line; Report Player by the
-- character once it isn't), offered only when C_ReportSystem.CanReportPlayer says so.
local function menuOf(ns)
    local got
    local openMenu = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(owner, keys, values, current, onPick)
        got = { keys = keys, values = values, onPick = onPick }
    end
    local row = rows(ns)[1]
    row:GetScript("OnClick")(row, "RightButton")
    DaylightUI.Widgets.OpenMenu = openMenu
    return got
end
local function has(keys, k)
    for _, v in ipairs(keys) do if v == k then return true end end
    return false
end

T.test("lfg: Report on a whisper reports its chat line, or the player once the line is gone", function()
    local ns = load()
    people()
    open(ns)
    tab(ns, "whispers")
    whisper("lfg rfc?", "Gorrak Stonefist", "Player-1-0001")
    local line = lineID
    frame(5)
    local got = menuOf(ns)
    T.truthy(has(got.keys, "report"), "Report offered")
    T.truthy(type(got.values.report) == "string" and got.values.report ~= "", "with a word")
    got.onPick("report")
    local r = LW.Calls("Report")
    T.eq(#r, 1, "the game's report window opened")
    T.eq(r[1][1], Enum.ReportType.Chat, "a chat report")
    T.eq(r[1][2], "Gorrak Stonefist")
    T.eq(r[1][3].chatLineID, line, "by the whisper's chat line")
    T.eq(r[1][4], false, "not a Battle.net report")
    -- The chat line gone: the player, by the character.
    LW.ChatLineGone(line)
    got = menuOf(ns)
    T.truthy(has(got.keys, "report"), "still offered")
    got.onPick("report")
    r = LW.Calls("Report")
    T.eq(#r, 2)
    T.eq(r[2][1], Enum.ReportType.Friend, "a player report")
    T.eq(r[2][3].guid, "Player-1-0001", "by the character")
    -- The game says no: not offered.
    LW.Unreportable(true)
    got = menuOf(ns)
    T.falsy(has(got.keys, "report"), "not offered when the game can't report them")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: Report on a whisper with a secret guid goes by its chat line, never errors", function()
    local ns = load()
    people()
    open(ns)
    tab(ns, "whispers")
    whisper("hi", "Gorrak Stonefist", stub.Secret("Player-1-0001"))
    local line = lineID
    frame(5)
    local got = menuOf(ns)
    if got then
        T.truthy(has(got.keys, "report"), "the line still reports")
        LW.ChatLineGone(line)
        got = menuOf(ns)
        T.falsy(got and has(got.keys, "report"), "no line and no plain guid: nothing to report by")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
