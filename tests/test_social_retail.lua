local stub = require("stub")
local SW = require("socialworld")
local SR = require("socialretail")

-- The social window on retail: its own tabs on top of Forever's.

local function load(spec)
    stub.Load({ game = "retail", before = SR.world(spec) })
    return stub.social
end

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

local function open(ns, tab)
    SW.Toggle(tab)
    frame(20)
    return ns.Window.frame
end

local function tab(ns, id)
    stub.Key(function() ns.Window.ShowTab(id, true) end)
    frame(20)
end

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

local function tabs(f)
    local out = {}
    for _, b in ipairs(f.tabs) do
        T.truthy(b:IsShown(), b.id .. " shows")
        out[#out + 1] = b.id
    end
    return table.concat(out, " ")
end

T.test("social retail: the game's six tabs, in its order, none over the title", function()
    local ns = load()
    local f = open(ns)
    T.eq(tabs(f), "friends allies quickjoin requests recruit raid")
    local room = 0
    for _, b in ipairs(f.tabs) do room = room + b:GetWidth() + DaylightUI.Win.TAB_GAP end
    T.truthy(room < f:GetWidth() - 120, "room for the title: " .. room .. " of " .. f:GetWidth())
    for _, id in ipairs({ "allies", "quickjoin", "requests", "recruit", "raid", "friends" }) do
        tab(ns, id)
        T.eq(f.current, id)
    end
    clean()
end)

T.test("social retail: the game asked for Quick Join or Recruit opens that tab", function()
    local ns = load()
    local f = open(ns, 3)
    T.eq(f.current, "quickjoin")
    SW.Toggle(); frame(20)
    open(ns, 5)
    T.eq(f.current, "recruit")
    clean()
end)

T.test("social retail: a tab the game has off is not there, and comes back when it is on", function()
    local ns = load({ off = { quickjoin = true } })
    local f = open(ns)
    T.eq(tabs(f), "friends allies requests recruit raid")
    SR.System("quickjoin", true); frame(5)
    T.eq(tabs(f), "friends allies quickjoin requests recruit raid")
    clean()
end)

T.test("social retail: a tab going off while it is open moves to a tab that is on, in a fight too", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "recruit")
    stub.SetConditions({ combat = true })
    SR.System("recruit", false); frame(20)
    T.eq(f.current, "friends")
    T.eq(tabs(f), "friends allies quickjoin requests raid")
    stub.SetConditions({ combat = false })
    clean()
end)

T.test("social retail: off while closed, the page it was left on opens on a tab that is on", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "quickjoin")
    SW.Toggle(); frame(20)
    SR.System("quickjoin", false)
    open(ns)
    T.eq(f.current, "friends")
    clean()
end)

T.test("social: Forever keeps its four tabs and its width", function()
    stub.Load({ before = SW.world() })
    local f = open(stub.social)
    T.eq(tabs(f), "friends allies requests raid")
    T.eq(stub.social.Window.W, 520)
    clean()
end)

local function plain(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end

-- Quick Join's rows as "names / queues / button".
local function groups(ns)
    local out = {}
    for _, b in ipairs(ns.QuickJoin.page.stack.pieces) do
        out[#out + 1] = plain(b.name:GetText()) .. " / " .. plain(b.sub:GetText()) .. " / " .. b.join.text:GetText() .. (b.join.off and " off" or "")
    end
    return table.concat(out, "\n")
end

local function ask() return DaylightUI.Widgets.Asking() end
local function role(i) return DaylightUIAsk.preview.duiRoles[i] end
local function click(b) stub.Key(function() b:Click() end) end

T.test("social retail: Quick Join lists each group, who is in it and all it is queued for, friends first", function()
    local ns = load()
    local f = open(ns, 3)
    T.eq(groups(ns), "Wren, Aldous, Stranger-Area52 / Ara-Kara, The Dawnbreaker / Join\nBryn / \"Weekly key, chill\" / Sign Up")
    T.truthy(plain(ns.Window.Tab("quickjoin").text:GetText()):find(" 2", 1, true), "count on the tab")
    clean()
end)

T.test("social retail: joining a queued group asks the roles it needs and sends the picked ones", function()
    local ns = load()
    open(ns, 3)
    click(ns.QuickJoin.page.stack.pieces[1].join)
    T.truthy(ask(), "asks")
    T.truthy(role(2).off, "no healer needed")
    T.falsy(role(1).off)
    click(role(1)); click(role(3)); click(role(1))
    click(DaylightUIAsk.foot.buttons[1]); frame(5)
    local c = SW.Calls("RequestToJoin")
    T.eq(#c, 1)
    T.deq(c[1], { "Party-1", true, false, false }, "tank only, and the last role can't be let go")
    clean()
end)

T.test("social retail: a premade group is signed up for without the game's pop-up", function()
    local ns = load()
    SW.state.roles, SW.state.picked = { false, true, true }, { false, true, false }
    open(ns, 3)
    click(ns.QuickJoin.page.stack.pieces[2].join)
    T.falsy(role(1):IsShown(), "a mage's no tank")
    click(DaylightUIAsk.foot.buttons[1])
    T.deq(SW.Calls("ApplyToGroup")[1], { 77, false, true, false })
    T.eq(#SW.Calls("ApplicationDialog"), 0)
    clean()
end)

T.test("social retail: a premade group opens on the group finder's card when that window is on", function()
    local ns = load()
    local R, seen = DaylightUI.Lfg.Retail, nil
    R.ShowGroup = function(id) seen = id; return true end
    open(ns, 3)
    click(ns.QuickJoin.page.stack.pieces[2].join)
    T.eq(seen, 77); T.falsy(ask())
    seen = nil
    click(ns.QuickJoin.page.stack.pieces[1].join)
    T.isnil(seen, "a queued group still asks its roles"); T.truthy(ask())
    clean()
end)

T.test("social retail: a group that goes away stays in its place, grayed, until the page opens again", function()
    local ns = load()
    local f = open(ns, 3)
    SR.GroupIs("Party-1", nil); frame(3)
    T.eq(groups(ns), "Wren, Aldous, Stranger-Area52 / Ara-Kara, The Dawnbreaker / Join off\nBryn / \"Weekly key, chill\" / Sign Up")
    local tipped = ns.QuickJoin.page.stack.pieces[1]
    tipped:GetScript("OnEnter")(tipped)
    SR.GroupIs("Party-9", { leader = "Player-2-B", members = { { guid = "Player-2-B" } }, canJoin = true, needDamage = true,
        queues = { { clientID = 9, needDamage = true, queueData = { queueType = "lfg", lfgIDs = { 12 } } } } }); frame(3)
    T.eq(#ns.QuickJoin.page.stack.pieces, 3, "a new one goes last")
    tab(ns, "friends"); tab(ns, "quickjoin")
    T.eq(#ns.QuickJoin.page.stack.pieces, 2, "read again")
    clean()
end)

T.test("social retail: one queue ending is replaced in its place, and more than six end in a count", function()
    local ns = load()
    open(ns, 3)
    local q = {}
    for i = 2, 9 do q[#q + 1] = { clientID = i, queueData = { queueType = "lfg", lfgIDs = { i == 2 and 12 or 100 + i } } } end
    SR.GroupIs("Party-1", { queues = { q[1], q[2] } }); frame(3)
    T.truthy(groups(ns):find("Queue 103, The Dawnbreaker", 1, true), groups(ns))
    SR.GroupIs("Party-1", { queues = q }); frame(3)
    T.truthy(groups(ns):find("+3", 1, true), groups(ns))
    clean()
end)

T.test("social retail: in a group already, Join is off and says why", function()
    local ns = load()
    _G.IsInGroup = function() return true end
    open(ns, 3)
    T.truthy(ns.QuickJoin.page.stack.pieces[1].join.off)
    clean()
end)

T.test("social retail: Quick Join's right-click whispers a member", function()
    local ns = load()
    open(ns, 3)
    local seen
    local real = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, keys, values) seen = { keys = keys, values = values } end
    ns.QuickJoin.page.stack.pieces[1]:GetScript("OnClick")(ns.QuickJoin.page.stack.pieces[1], "RightButton")
    DaylightUI.Widgets.OpenMenu = real
    T.eq(#seen.keys, 3)
    T.eq(seen.values[seen.keys[1]], "Whisper Wren")
    clean()
end)

T.test("social retail: no groups says so", function()
    local ns = load({ groups = {} })
    open(ns, 3)
    T.truthy(ns.QuickJoin.page.note:IsShown())
    T.eq(ns.Window.Tab("quickjoin").text:GetText(), "Quick Join")
    clean()
end)

-- Recruit's list as "name / sub", with a reward row's button or state.
local function raf(ns)
    local out = {}
    for _, b in ipairs(ns.Recruit.page.stack.pieces) do
        if b.isSection then out[#out + 1] = "[" .. b.text:GetText() .. " " .. (b.count:GetText() or "") .. "]"
        else
            local right = b.go and b.go:IsShown() and (" / " .. b.go.text:GetText()) or b.state and b.state:GetText() ~= "" and (" / " .. b.state:GetText()) or ""
            out[#out + 1] = plain(b.name:GetText()) .. " / " .. plain(b.sub:GetText()) .. right
        end
    end
    return table.concat(out, "\n")
end

T.test("social retail: Recruit shows the next reward, then every recruit, online first", function()
    local ns = load()
    open(ns, 5)
    local text = raf(ns)
    T.truthy(text:find("Swift Zhevra / ", 1, true), text)
    T.truthy(text:find("[RECRUITED FRIENDS 2 / 10]", 1, true), text)
    T.eq(ns.Recruit.rows[1].recruit.id, "WowAccount-0-1")
    T.eq(ns.Recruit.rows[2].recruit.id, "WowAccount-0-2")
    T.falsy(ns.Recruit.page.note:IsShown())
    clean()
end)

T.test("social retail: a recruit's ready reward is claimed from its star, in the click, and shows claimed", function()
    local ns = load()
    open(ns, 5)
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local row = ns.Recruit.rows[1]
    for _, g in ipairs(row.gifts) do g:GetScript("OnEnter")(g); g:GetScript("OnLeave")(g) end
    stub.Key(function() SW.Press(row.gifts[2]) end)
    T.eq(#SW.Calls("ClaimActivityReward"), 0, "one still being earned does nothing")
    stub.Key(function() SW.Press(row.gifts[1]) end)
    T.deq(SW.Calls("ClaimActivityReward"), { { 1, "acc1" } })
    T.truthy(tostring(ns.Recruit.rows[1].gifts[1].file):find("check"), "claimed")
    frame(5)
    clean()
end)

T.test("social retail: picking a recruit opens the side card and its buttons", function()
    local ns = load()
    local f = open(ns, 5)
    click(ns.Recruit.rows[1]); frame(20)
    local d = ns.Recruit.page.detail
    T.truthy(d:IsOpen())
    local out = {}
    for _, b in ipairs(d.buttons) do if b:IsShown() then out[#out + 1] = b.text:GetText() end end
    T.truthy(#out >= 3, table.concat(out, ", "))
    click(ns.Recruit.rows[1]); frame(20)
    T.falsy(d:IsOpen())
    clean()
end)

T.test("social retail: removing a recruit asks, and the game's call runs in the answer's click", function()
    local ns = load()
    open(ns, 5)
    local r = ns.Recruit.rows[1].recruit
    ns.Recruit.AskRemove(r)
    DaylightUIAsk.input:SetText("yes")
    stub.Key(function() SW.Press(DaylightUIAsk.foot.buttons[1]) end)
    T.eq(#SW.Calls("RemoveRAFRecruit"), 0, "not without the word")
    DaylightUIAsk.input:SetText("remove")
    stub.Key(function() SW.Press(DaylightUIAsk.foot.buttons[1]) end)
    T.deq(SW.Calls("RemoveRAFRecruit"), { { "WowAccount-0-1" } })
    clean()
end)

T.test("social retail: the reward lists: claimed and ready said, older ones claimed one a click", function()
    local ns = load()
    open(ns, 5)
    click(ns.Recruit.page.chips[1])
    local text = raf(ns)
    T.truthy(text:find("Explorer's Jungle Hopper / .- / Claimed"), text)
    click(ns.Recruit.page.chips[2])
    T.truthy(raf(ns):find("Old Rocket"), raf(ns))
    stub.Key(function() SW.Press(ns.Recruit.nextRow.go) end)
    T.deq(SW.Calls("ClaimNextReward"), { { 1 } })
    clean()
end)

T.test("social retail: a call the game refuses to addons says where to do it instead", function()
    local ns = load()
    open(ns, 5)
    SW.state.refuse = { ["C_RecruitAFriend.ClaimNextReward"] = true }
    local said
    DaylightUI.Print = function(t) said = t end
    click(ns.Recruit.page.chips[2])
    stub.Key(function() SW.Press(ns.Recruit.nextRow.go) end)
    T.truthy(said and said:find("own window"), tostring(said))
end)

T.test("social retail: the link: made in a click, then shown selected to copy when it arrives", function()
    local ns = load()
    open(ns, 5)
    click(ns.Recruit.page.add)
    T.eq(ask().key, "raflink")
    stub.Key(function() SW.Press(DaylightUIAsk.foot.buttons[1]) end)
    T.eq(#SW.Calls("GenerateRecruitmentLink"), 1)
    T.isnil(ask())
    SW.state.raf.recruitmentInfo = { recruitmentCode = "x", recruitmentURL = "https://battle.net/recruit/x", expireTime = time() + 86400, remainingTimeSeconds = 86400,
        totalUses = 4, remainingUses = 3, sourceRealm = "Area 52", sourceFaction = "Horde" }
    stub.FireEvent("RAF_INFO_UPDATED", C_RecruitAFriend.GetRAFInfo())
    T.eq(DaylightUIAsk.input:GetText(), "https://battle.net/recruit/x")
    clean()
end)

T.test("social retail: Recruit before the game's answer, with no recruits, and with friends turned off", function()
    local ns = load({ raf = false })
    open(ns, 5)
    T.truthy(ns.Recruit.page.note:IsShown())
    click(ns.Recruit.page.add)
    local info = SR.Raf(); info.recruits = {}
    SW.state.raf = info
    stub.FireEvent("RAF_INFO_UPDATED", info); frame(5)
    T.truthy(ns.Recruit.page.note:IsShown(), "no recruits")
    T.truthy(ns.Recruit.page.chips[2]:IsShown())
    clean()
end)

T.test("social retail: two accounts of one person offline are told apart", function()
    local info = SR.Raf()
    info.recruits[2].bnetAccountID = 6
    local ns = load({ raf = info })
    open(ns, 5)
    T.truthy(ns.Recruit.rows[1].recruit.name ~= ns.Recruit.rows[2].recruit.name)
    clean()
end)

-- The rows of the friends page, by name.
local function names(ns, page)
    local out = {}
    for _, b in ipairs(ns[page].rows) do out[#out + 1] = b.spec.friend and b.spec.friend.account or b.spec.ally.guid end
    return table.concat(out, " ")
end

-- Opens a menu through fn and hands back its rows, words and pick.
local function menu(fn)
    local W, got = DaylightUI.Widgets, nil
    local was = W.OpenMenu
    W.OpenMenu = function(owner, keys, values, current, onPick, width, opts)
        got = { keys = keys, values = values, pick = onPick, opts = opts or {} }
    end
    fn()
    W.OpenMenu = was
    return got
end

T.test("social retail: the friends filter: several at once, any in a group, every group agreeing", function()
    local ns = load()
    open(ns, 1)
    local before = #ns.Friends.rows
    local m = menu(function() click(ns.Friends.page.filter) end)
    m.pick("status:2"); m.pick("status:3")
    T.eq(names(ns, "Friends"), "Jonno Riven")
    T.truthy(m.opts.checked("status:2"))
    m.pick("tags:1")
    T.eq(names(ns, "Friends"), "")
    T.truthy(ns.Friends.page.note:IsShown())
    ns.Friends.page.filter:GetScript("OnClick")(ns.Friends.page.filter, "RightButton")
    T.eq(#ns.Friends.rows, before, "right-click shows everyone")
    clean()
end)

T.test("social retail: a friend's tags: on the hover's data, and saved once after the last click", function()
    local ns = load()
    open(ns, 1)
    local f = ns.Friends.rows[1].spec.friend
    T.eq(ns.Data.TagWords(f), "Dungeons, Healer")
    local m = menu(function() ns.Friends.TagMenu(ns.Friends.rows[1], f) end)
    m.pick("tag2"); m.pick("tag9")
    T.eq(#SW.Calls("SetFriendTags"), 0)
    stub.RunTimers()
    T.deq(SW.Calls("SetFriendTags"), { { 1, { 2, 3 } } })
    clean()
end)

T.test("social retail: a recruit friend can be summoned from the menu, others can't", function()
    local ns = load()
    open(ns, 1)
    SW.state.canSummon = true
    local m = menu(function() ns.Friends.Menu(ns.Friends.rows[1], ns.Friends.rows[1].spec.friend) end)
    T.truthy(m.values.summon)
    m.pick("summon")
    T.eq(#SW.Calls("SummonFriend"), 1)
    T.isnil(menu(function() ns.Friends.Menu(ns.Friends.rows[2], ns.Friends.rows[2].spec.friend) end).values.summon)
    clean()
end)

T.test("social retail: a friend's houses come as a menu, and a click visits", function()
    local ns = load()
    open(ns, 1)
    local row = ns.Friends.rows[1]
    SW.state.houses = { { houseName = "Dawn Cottage", ownerName = "Mara", plotID = 4, neighborhoodName = "Founder's Point", neighborhoodGUID = "N1", houseGUID = "H1" } }
    local m = menu(function() ns.Friends.Houses(row, row.spec.friend); frame(3) end)
    T.truthy(m.values[1]:find("Dawn Cottage"))
    stub.Key(function() m.pick(1) end)
    T.deq(SW.Calls("VisitHouse"), { { "N1", "H1", 4 } })
    clean()
end)

T.test("social retail: ignoring takes your target, or asks for a name", function()
    local ns = load()
    open(ns, 1)
    local said = {}
    ns.Data.Ignore = function(n) said[#said + 1] = n end
    SW.state.target = "Grubnak-Area52"
    ns.Friends.Block()
    T.deq(said, { "Grubnak-Area52" })
    SW.state.target = nil
    ns.Friends.Block()
    T.eq(ask().key, "prompt")
    clean()
end)

T.test("social retail: the allies filter uses the game's own categories", function()
    local ns = load()
    open(ns, 6)
    local m = menu(function() click(ns.Allies.page.filter) end)
    m.pick("category:2")
    T.eq(names(ns, "Allies"), "Player-1 Player-2 Player-5")
    m.pick("status:4")
    T.eq(names(ns, "Allies"), "Player-5")
    clean()
end)

T.test("social retail: a story raid locks the Raid tab, also when the game asks for it", function()
    local ns = load()
    SW.state.storyRaid = true
    local f = open(ns, 4)
    T.eq(f.current, "friends")
    T.truthy(ns.Window.Tab("raid").off)
    SW.state.storyRaid = false
    ns.Window.Header()
    T.falsy(ns.Window.Tab("raid").off)
    clean()
end)

T.test("social retail: Quick Join is pointed out once, until its tab has been opened", function()
    local ns = load()
    local f = open(ns, 1)
    T.truthy(ns.QuickJoin.pointed)
    tab(ns, "quickjoin")
    T.truthy(GetCVarBitfield("closedInfoFrames", LE_FRAME_TUTORIAL_FRIENDS_LIST_QUICK_JOIN))
    clean()
end)

T.test("social retail: the hover of a queued friend says for what", function()
    local ns = load()
    open(ns, 1)
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    for _, b in ipairs(ns.Friends.rows) do ns.Friends.Tip(b, b.spec.friend) end
    clean()
end)

T.test("social retail: the first Real ID request brings the game's warning, once it was read never again", function()
    local ns = load()
    local info = _G.BNGetInfo
    _G.BNGetInfo = function() return 1, "Me#1", nil, "", false, false, true end
    ns.Data.Invites = function() return { { id = 1, account = "Ann", level = 2 } } end
    local set
    local was = SetCVar
    _G.SetCVar = function(k, v) set = k .. "=" .. v end
    open(ns, 2)
    T.eq(ask() and ask().key, "realid")
    stub.Key(function() SW.Press(DaylightUIAsk.foot.buttons[1]) end)
    _G.SetCVar, _G.BNGetInfo = was, info
    T.eq(set, "pendingInviteInfoShown=1")
    SW.state.realIDSeen = true
    tab(ns, "friends"); tab(ns, "requests")
    T.isnil(ask())
    clean()
end)

-- What 3.1 saved for a player who changed nothing (later: saved again by 3.2 or newer).
local function from31(game, enabled, later)
    local saved = require("release_check").From31("forever")
    for _, p in pairs(saved.profileData) do
        p.socialRetail1 = later or nil
        p.modules.Social = enabled ~= nil and { enabled = enabled } or nil
    end
    return stub.Load({ game = game, before = function() _G.DaylightUIDB = saved end })
end

T.test("social retail: Daylight UI's window is on for every player, a pick after that stays", function()
    local DUI = from31("retail")
    T.eq(DUI:Get("Social", "enabled"), true, "from 3.1")
    -- 3.2 to 3.5.3 switched it off by themselves for a profile that was there before.
    DUI = from31("retail", false, true)
    T.eq(DUI:Get("Social", "enabled"), true, "switched off by the update")
    DUI:Set("Social", "enabled", false)
    DUI.DB.OnLogout()
    DUI.DB.Init()
    T.eq(DUI:Get("Social", "enabled"), false, "picked off by the player, it stays off")
    T.eq(from31("forever"):Get("Social", "enabled"), true, "Forever has always had it")
    T.eq(from31("forever", false, true):Get("Social", "enabled"), false, "and a Forever player's pick stays")

    DUI = stub.Load({ game = "retail" })
    T.eq(DUI:Get("Social", "enabled"), true, "a fresh install")
    DUI:Set("Social", "enabled", false)
    DUI.Profiles.Create("Copy", DaylightUIDB.profileData[DUI.DB.activeName])
    DUI.DB.OnLogout()
    DUI.DB.Init()
    T.eq(DaylightUIDB.profileData.Copy.modules.Social.enabled, false, "a copy keeps the pick")
end)

-- With the social system off, the game opens its old FriendsFrame for everything.

local function old(spec)
    spec = spec or {}
    spec.system = false
    local ns = load(spec)
    frame(5)
    return ns
end

T.test("social retail: the game's old friends window (social system off) is replaced too", function()
    local ns = old()
    local f = ns.Window.frame
    SR.Game("ToggleFriendsFrame")
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f), "O opens Daylight UI's")
    T.falsy(FriendsFrame:IsVisible(), "the game's stays out of sight")
    T.eq(#SW.Calls("OldOnShow"), 0)
    SR.Game("ToggleFriendsFrame")
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "O closes it")
    SR.Game("ToggleFriendsFrame")
    frame(20)
    ns.Window.Close()
    frame(20)
    T.falsy(FriendsFrame:IsShown(), "its X closes the game's with it, so the next O opens")
    clean()
end)

T.test("social retail: the old window asked for a tab opens that page, also while open", function()
    local ns = old()
    local f = ns.Window.frame
    local function ask(want, name, ...)
        SR.Game(name, ...)
        frame(20)
        T.truthy(DaylightUI.Win.IsOpen(f), want .. " opens")
        T.eq(f.current, want)
    end
    ask("raid", "ToggleRaidFrame")
    ask("quickjoin", "ToggleFriendsFrame", 4)
    ns.Window.Close(); frame(20)
    ask("allies", "ToggleFriendsSubPanel", 2)
    ns.Window.Close(); frame(20)
    ask("recruit", "ToggleFriendsSubPanel", 3)
    ns.Window.Close(); frame(20)
    ns.Friends.folds.ignored = true
    ask("friends", "ToggleIgnorePanel")
    T.falsy(ns.Friends.folds.ignored, "the Ignore list unfolded")
    clean()
end)

T.test("social retail: the old window's own switches being off doesn't empty the tabs", function()
    local ns = old({ off = { friends = true, raid = true, allies = true } })
    SR.Game("ToggleFriendsFrame")
    frame(20)
    T.eq(tabs(ns.Window.frame), "friends quickjoin requests recruit raid")
    clean()
end)

T.test("social retail: a /who answer still shows the game's Who list", function()
    local ns = old()
    local f = ns.Window.frame
    SR.Game("ShowWhoPanel")
    frame(20)
    T.truthy(FriendsFrame:IsVisible(), "closed: the game's list")
    T.falsy(DaylightUI.Win.IsOpen(f))
    T.truthy(ns.Window.swap.link:IsVisible(), "with a way to Daylight UI's")
    SR.Game("ToggleFriendsFrame"); frame(20)
    SR.Game("ToggleFriendsFrame"); frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f), "O opens Daylight UI's again after it")
    SR.Game("ShowWhoPanel"); frame(20)
    T.truthy(FriendsFrame:IsVisible(), "open: the list takes its place")
    T.falsy(DaylightUI.Win.IsOpen(f))
    ns.Window.swap.link:Click(); frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f), "and the link brings it back")
    T.falsy(FriendsFrame:IsVisible())
    SR.Game("ToggleFriendsFrame"); frame(20)
    -- The new system: only Who is left in the old window.
    ns = load(); frame(5)
    SR.Game("ShowWhoPanel"); frame(20)
    T.truthy(FriendsFrame:IsVisible(), "the new system: left alone")
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    clean()
end)

T.test("social retail: a /who answer in a fight waits for its end", function()
    local ns = old()
    stub.combat = true
    SR.Game("ShowWhoPanel"); frame(20)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "not Daylight UI's on some page")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED"); frame(20)
    T.truthy(FriendsFrame:IsVisible())
    clean()
end)

T.test("social retail: switched off, the old window has the link to switch back", function()
    local ns = old({ enabled = false })
    SR.Game("ToggleFriendsFrame", 3)
    frame(20)
    T.truthy(FriendsFrame:IsVisible(), "the game's window")
    local b = ns.Window.swap.link
    T.truthy(b and b:IsVisible(), "has the link")
    b:Click()
    frame(20)
    local f = ns.Window.frame
    T.truthy(f and DaylightUI.Win.IsOpen(f), "Daylight UI's in its place")
    T.eq(f.current, "raid", "on the same page")
    T.falsy(FriendsFrame:IsVisible())
    f.swap:Click()
    frame(20)
    T.truthy(FriendsFrame:IsVisible(), "and back")
    T.falsy(DaylightUI.Win.IsOpen(f))
    clean()
end)

T.test("social retail: the social system going on or off while playing", function()
    local ns = old()
    local f = ns.Window.frame
    SR.Social(true); frame(5)
    SR.Game("ToggleFriendsFrame"); frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f) and SocialUIFrame:IsShown(), "on: the new window's place")
    SR.Game("ToggleFriendsFrame"); frame(20)
    SR.Game("ShowWhoPanel"); frame(20)
    T.truthy(FriendsFrame:IsVisible(), "and Who is the game's")
    FriendsFrame:Hide(); frame(5)
    SR.Social(false); frame(5)
    SR.Game("ToggleFriendsFrame"); frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f) and FriendsFrame:IsShown() and not FriendsFrame:IsVisible(), "off: the old one's")
    clean()
    ns = load({ enabled = false }); frame(5)
    SR.Social(false); frame(5)
    SR.Game("ToggleFriendsFrame"); frame(5)
    T.truthy(ns.Window.swap.link:IsVisible(), "the link moves to the window that opens")
    clean()
end)
