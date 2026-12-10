local stub = require("stub")
local LW = require("lfgworld")

-- The group finder's whispers: Ask to Join, Invite's message, the tokens they fill,
-- and the English dungeon names.

local function load(spec)
    spec = spec or {}
    local world = LW.world(spec)
    stub.Load({ before = function()
        world()
        stub.units.player = { name = "Me", class = spec.class or "SHAMAN", isPlayer = true }
    end })
    return stub.lfg
end

-- The game's chat: what was sent, and a lockdown switch. Whisper boxes opened
-- instead (Daylight UI's own, through W.Prompt) and questions asked are kept too.
local function chat(opts)
    opts = opts or {}
    local rec = { sent = {}, boxes = {}, asks = {}, locked = opts.locked == true }
    _G.C_ChatInfo = _G.C_ChatInfo or {}
    C_ChatInfo.SendChatMessage = function(text, kind, lang, target)
        rec.sent[#rec.sent + 1] = { text = text, kind = kind, target = target }
    end
    C_ChatInfo.InChatMessagingLockdown = function() return rec.locked end
    DaylightUI.Widgets.Prompt = function(text) rec.boxes[#rec.boxes + 1] = text end
    DaylightUI.Widgets.Ask = function(spec) rec.asks[#rec.asks + 1] = spec end
    if opts.agreed ~= false then
        local root = DaylightUI.DB.Root()
        root.lfg = root.lfg or {}
        root.lfg.sendOK = true
    end
    return rec
end

-- The talents page's reading of the trees, made up: points per tree, left to right.
local function talents(ns, points, names)
    names = names or { "Elemental", "Enhancement", "Restoration" }
    DaylightUI.Book.TalentData.Read = function()
        local trees = {}
        for i, p in ipairs(points) do trees[i] = { name = names[i], spent = p, index = i } end
        return { trees = trees }
    end
    stub.Advance(2)   -- past the short memory a redrawing tooltip leans on
end

local GROUP, SOLO = 17, 18   -- LW.Sample: Gorrak's group of three, Ularanu alone

T.test("lfg: Ask to Join whispers the leader the filled message", function()
    local ns = load()
    local rec = chat()
    talents(ns, { 0, 11, 0 })
    local r = ns.Data.Result(GROUP)
    local done = false
    T.truthy(ns.Say.Ask(r, function() done = true end))
    T.eq(#rec.sent, 1, "one whisper")
    T.eq(rec.sent[1].kind, "WHISPER")
    T.eq(rec.sent[1].target, "Gorrak Stonefist", "to the leader")
    T.eq(rec.sent[1].text, "Hi! I am a enhancement shaman, 14. Inv please to Ragefire Chasm")
    T.eq(rec.sent[1].text, ns.Say.Preview(r), "the tooltip shows what is sent")
    T.truthy(done, "the row hears it")
    T.truthy(ns.Say.Asked(GROUP), "marked asked")
    T.eq(#rec.boxes, 0, "no whisper box")
end)

T.test("lfg: the first send asks first and shows the text; No sends nothing", function()
    local ns = load()
    local rec = chat({ agreed = false })
    local r = ns.Data.Result(GROUP)
    ns.Say.Ask(r)
    T.eq(#rec.sent, 0, "nothing before the answer")
    T.eq(#rec.asks, 1, "asked once")
    local text = ns.Say.Preview(r)
    T.truthy(string.find(rec.asks[1].text, text, 1, true), "the question shows the exact words")
    T.truthy(string.find(rec.asks[1].text, "Gorrak Stonefist", 1, true), "and who gets them")
    if rec.asks[1].onNo then rec.asks[1].onNo() end
    T.eq(#rec.sent, 0, "No sends nothing")
    T.falsy(ns.Say.Asked(GROUP), "nor marks it")
    T.isnil(DaylightUI.DB.Root().lfg and DaylightUI.DB.Root().lfg.sendOK, "No isn't remembered")

    stub.Advance(3)
    ns.Say.Ask(r)
    T.eq(#rec.asks, 2, "asked again after a No")
    rec.asks[2].onYes()
    T.eq(#rec.sent, 1, "Yes sends")
    T.eq(rec.sent[1].text, text)
    T.eq(DaylightUI.DB.Root().lfg.sendOK, true, "Yes is remembered for the account")

    stub.Advance(3)
    ns.Say.Ask(r)
    T.eq(#rec.asks, 2, "never asked again")
    T.eq(#rec.sent, 2, "sent straight away")
end)

T.test("lfg: one whisper per 2 s, the second click waits", function()
    local ns = load()
    local rec = chat()
    local group, solo = ns.Data.Result(GROUP), ns.Data.Result(SOLO)
    T.eq(ns.Say.Rest(), 0, "free at first")
    ns.Say.Ask(group)
    T.eq(#rec.sent, 1)
    T.near(ns.Say.Rest(), ns.Say.REST, 0.01, "the rest starts")
    T.falsy(ns.Say.Ask(group), "a second click right away waits")
    T.falsy(ns.Say.Invite(solo), "Invite shares the rest")
    T.falsy(ns.Say.Rested(), "and so does Unlist")
    T.eq(#rec.sent, 1, "still one whisper")
    T.eq(#LW.Calls("InviteUnit"), 0, "no invite")
    stub.Advance(1)
    T.near(ns.Say.Rest(), 1, 0.01, "one second left")
    T.falsy(ns.Say.Ask(group))
    stub.Advance(1.01)
    T.eq(ns.Say.Rest(), 0, "free again")
    T.truthy(ns.Say.Ask(group))
    T.eq(#rec.sent, 2, "the next click sends")
end)

T.test("lfg: a hidden name or a long message opens an empty whisper, nothing is sent", function()
    local ns = load()
    local rec = chat()
    -- A name that reads secret: nothing goes out, and there is no one to open a box to.
    T.falsy(ns.Say.Send(stub.Secret("Gorrak Stonefist"), "hi"), "not sent")
    T.eq(#rec.sent, 0)
    T.eq(#rec.boxes, 0, "no box to a hidden name")
    local r = ns.Data.Result(GROUP)
    r.leader.name = stub.Secret("Gorrak Stonefist")
    T.falsy(ns.Say.Ask(r), "Ask to Join does nothing")
    T.eq(#rec.sent, 0)
    T.eq(ns.Say.Rest(), 0, "and starts no rest")

    -- A message over 255 bytes: an empty whisper to type in instead.
    T.falsy(ns.Say.Send("Gorrak Stonefist", string.rep("a", 256)), "too long")
    T.eq(#rec.sent, 0, "nothing sent")
    T.eq(#rec.boxes, 1, "a whisper box opens")
    T.truthy(ns.Say.Send("Gorrak Stonefist", string.rep("a", 255)), "255 bytes go")
    T.eq(#rec.sent, 1)

    ns.Say.SetAskMessage(string.rep("b", 300))
    stub.Advance(3)
    r = ns.Data.Result(GROUP)
    local done = false
    ns.Say.Ask(r, function() done = true end)
    T.eq(#rec.sent, 1, "a long Ask to Join message isn't sent")
    T.eq(#rec.boxes, 2, "its whisper box opens")
    T.truthy(done, "the row still hears it")
    T.truthy(ns.Say.Asked(GROUP), "and it counts as asked")
    T.eq(ns.Say.Rest(), 0, "no rest for a whisper typed by hand")
end)

T.test("lfg: in chat lockdown nothing is sent", function()
    local ns = load()
    local rec = chat({ locked = true })
    T.falsy(ns.Say.Send("Gorrak Stonefist", "hi"))
    T.eq(#rec.sent, 0)
    ns.Say.Ask(ns.Data.Result(GROUP))
    T.eq(#rec.sent, 0, "Ask to Join sends nothing")
    T.truthy(#rec.boxes >= 1, "a whisper box opens instead")
    T.eq(#rec.asks, 0, "no first-send question for a whisper that can't go")
    stub.Advance(3)
    ns.Say.Invite(ns.Data.Result(SOLO))
    T.eq(#LW.Calls("InviteUnit"), 1, "the invite still goes")
    T.eq(#rec.sent, 0, "its message doesn't")
    rec.locked = false
    stub.Advance(3)
    ns.Say.Ask(ns.Data.Result(GROUP))
    T.eq(#rec.sent, 1, "sent once the lockdown ends")
end)

T.test("lfg: Invite invites and then whispers the invite message", function()
    local ns = load()
    local rec = chat()
    local order = {}
    C_PartyInfo.InviteUnit = function(name) order[#order + 1] = "invite " .. name end
    local send = C_ChatInfo.SendChatMessage
    C_ChatInfo.SendChatMessage = function(text, kind, lang, target)
        order[#order + 1] = "whisper " .. target
        send(text, kind, lang, target)
    end
    local done = false
    T.truthy(ns.Say.Invite(ns.Data.Result(SOLO), function() done = true end))
    T.eq(table.concat(order, ", "), "invite Ularanu Seachaser, whisper Ularanu Seachaser", "invite first")
    T.eq(rec.sent[1].text, "Hey! Want to join Ragefire Chasm?", "the default invite message")
    T.truthy(done)
    T.near(ns.Say.Rest(), ns.Say.REST, 0.01, "the rest starts")

    DaylightUI:Set("GroupFinder", "inviteMessage", "Come along to %dungeon%, %class% here")
    stub.Advance(3)
    ns.Say.Invite(ns.Data.Result(SOLO))
    T.eq(rec.sent[2].text, "Come along to Ragefire Chasm, shaman here", "the player's own message")
end)

T.test("lfg: a long invite message is split at spaces", function()
    local ns = load()
    local rec = chat()
    local words = {}
    for i = 1, 80 do words[i] = "word" .. i end
    local long = table.concat(words, " ")
    T.truthy(#long > 255)
    DaylightUI:Set("GroupFinder", "inviteMessage", long)
    ns.Say.Invite(ns.Data.Result(SOLO))
    T.truthy(#rec.sent >= 2, "more than one whisper")
    local back = {}
    for _, s in ipairs(rec.sent) do
        T.truthy(#s.text <= 255, "each at most 255 bytes")
        T.falsy(string.find(s.text, "^%s") or string.find(s.text, "%s$"), "cut at a space")
        back[#back + 1] = s.text
    end
    T.eq(table.concat(back, " "), long, "nothing lost, no word cut")
    T.eq(#LW.Calls("InviteUnit"), 1, "one invite")
end)

T.test("lfg: every token fills from the player and the listing", function()
    local ns = load({ roles = { tank = true, healer = true, dps = false } })
    chat()
    talents(ns, { 5, 5, 3 })
    local r = ns.Data.Result(GROUP)
    local say = ns.Say.Fill("%class%|%level%|%talents%|%role%|%dungeon%|%dungeon_en%|%other%|50%", r)
    T.eq(say, "shaman|14|elemental|tank or healer|Ragefire Chasm|Ragefire Chasm|%other%|50%", "a tie goes to the leftmost tree")

    -- Another language: the game names the dungeon its way, %dungeon_en% stays English.
    LW.ACTIVITIES[798].shortName = "Flammenschlund"
    ns.Data.Forget()
    ns.Data.activities[798] = nil
    local ok = pcall(function()
        T.eq(ns.Say.Fill("%dungeon% / %dungeon_en%", r), "Flammenschlund / Ragefire Chasm")
    end)
    LW.ACTIVITIES[798].shortName = ""
    T.truthy(ok, "the dungeon in the game's words and in English")

    -- Tree words: the game's own on an English client, the English word elsewhere.
    local locale = _G.GetLocale
    _G.GetLocale = function() return "deDE" end
    talents(ns, { 0, 2, 30 }, { "Elementar", "Verstärkung", "Wiederherstellung" })
    T.eq(ns.Say.Fill("%talents%", r), "restoration")
    _G.GetLocale = function() return "enUS" end
    talents(ns, { 0, 2, 30 })
    T.eq(ns.Say.Fill("%talents%", r), "restoration")
    _G.GetLocale = locale

    -- All three roles, and the Ask to Join message per character.
    C_LFGListRoles.SetRoles({ tank = true, healer = true, dps = true })
    T.eq(ns.Say.Fill("%role%", r), "tank, healer or dps")
    T.eq(ns.Say.AskMessage(), ns.Say.ASK_DEFAULT)
    ns.Say.SetAskMessage("LF %dungeon_en%, %role%")
    T.eq(DaylightUI.DB.Character().lfg.askMessage, "LF %dungeon_en%, %role%", "kept per character")
    T.eq(ns.Say.Preview(r), "LF Ragefire Chasm, tank, healer or dps")
    ns.Say.SetAskMessage("")
    T.eq(ns.Say.AskMessage(), ns.Say.ASK_DEFAULT, "empty goes back to the default")
end)

T.test("lfg: a token with nothing to say leaves no gap or double space", function()
    local ns = load()
    chat()
    local r = ns.Data.Result(GROUP)
    -- No talent points, no roles picked, no listing.
    talents(ns, { 0, 0, 0 })
    C_LFGListRoles.SetRoles({ tank = false, healer = false, dps = false })
    T.eq(ns.Say.Preview(r), "Hi! I am a shaman, 14. Inv please to Ragefire Chasm")
    T.eq(ns.Say.Fill("Role: %role%. Bye", r), "Role:. Bye")
    T.eq(ns.Say.Fill("%role% here", r), "here")
    T.eq(ns.Say.Fill("a, %role%, b", r), "a, b")
    T.eq(ns.Say.Fill("I am %class%, %role%.", r), "I am shaman.")
    T.eq(ns.Say.Fill("I am %class%, %role%", r), "I am shaman")
    T.eq(ns.Say.Fill("Hi %talents% %role% %class%!", r), "Hi shaman!")
    T.eq(ns.Say.Fill("Inv to %dungeon_en%", {}), "Inv to")
    -- The level unknown (a fresh login), the class known.
    _G.UnitLevel = function() return nil end
    T.eq(ns.Say.Fill(ns.Say.ASK_DEFAULT, r), "Hi! I am a shaman. Inv please to Ragefire Chasm")
    for _, s in ipairs({ ns.Say.Fill(ns.Say.ASK_DEFAULT, r), ns.Say.Fill(ns.Say.ASK_DEFAULT, {}) }) do
        T.falsy(string.find(s, "  ", 1, true), "no double space: " .. s)
        T.falsy(string.find(s, " [,%.]"), "no space before a comma or stop: " .. s)
        T.falsy(string.find(s, ",%s*[,%.]"), "no dangling comma: " .. s)
        T.falsy(string.find(s, "%s$"), "no trailing space: " .. s)
    end
end)

T.test("lfg: every dungeon the game offers has an English name", function()
    local ns = load()
    local seen = 0
    for _, cat in ipairs(C_LFGList.GetAvailableCategories()) do
        if cat == 2 or cat == 114 then
            for _, id in ipairs(C_LFGList.GetAvailableActivities(cat)) do
                seen = seen + 1
                T.truthy(ns.Names.English(id), "an English name for activity " .. id .. " (" .. ns.Data.ActivityName(id) .. ")")
            end
        end
    end
    T.truthy(seen > 0, "the fake game offers dungeons")
    -- Forever's own dungeons.
    for id, name in pairs({ [1981] = "Excavation Site: Wetlands", [1982] = "Ruins of Lordaeron", [1983] = "City of Dalaran",
        [1984] = "Hall of Thanes", [1978] = "The Shaper's Terrace", [1985] = "The Drowned City" }) do
        T.eq(ns.Names.English(id), name)
    end
    -- One known only by its instance map.
    LW.ACTIVITIES[4242] = { fullName = "Herrenhaus Nebelmantel", shortName = "", categoryID = 2, groupFinderActivityGroupID = 285,
        minLevelSuggestion = 30, maxLevelSuggestion = 40, maxNumPlayers = 5, displayType = 1, orderIndex = 9, mapID = 3109 }
    local ok, err = pcall(function()
        T.eq(ns.Names.English(4242), "Manor Mistmantle", "found by its map")
        T.isnil(ns.Names.English(4243), "an unknown activity has none")
        T.isnil(ns.Names.English(stub.Secret(798)), "nor a secret id")
    end)
    LW.ACTIVITIES[4242] = nil
    ns.Data.activities[4242] = nil
    if not ok then error(err, 0) end
end)

T.test("lfg: the asked mark is this session's only", function()
    local ns = load()
    chat()
    ns.Say.Ask(ns.Data.Result(GROUP))
    T.truthy(ns.Say.Asked(GROUP))
    T.falsy(ns.Say.Asked(SOLO), "only the one asked")
    ns = load()   -- a reload
    T.falsy(ns.Say.Asked(GROUP), "gone after a reload")
    for _, v in pairs(DaylightUI.DB.Root().lfg or {}) do
        T.falsy(type(v) == "table" and v[GROUP], "nothing saved")
    end
end)
