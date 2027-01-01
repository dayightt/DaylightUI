local stub = require("stub")
local LR = require("lfgretail")

-- Retail's group finder: roles, and the Dungeons page with its queue.

local HEROIC, NORMAL, FOLLOWER = -189, -188, -197

local function open(queue, spec)
    spec = spec or {}
    spec.queue = queue
    local DUI = stub.Load({ game = "retail", before = LR.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    return R, R.frame.pages.dungeons, LR.queue, DUI
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b, button) stub.Key(function() b:Click(button) end); LR.Settle(12) end
local function rows(page, kind)
    local out = {}
    for _, d in ipairs(page.table.rows) do if d.kind == kind then out[#out + 1] = d end end
    return out
end
local function find(page, id)
    for i, d in ipairs(page.table.rows) do if d.id == id then return d, i end end
end
local function press(page, id)
    local _, i = find(page, id)
    T.truthy(i and page.table:Row(i), "row " .. tostring(id) .. " is in view")
    click(page.table:Row(i))
end
local function hover(b) b:GetScript("OnEnter")(b); return LR.Tip() end
local function tipOf(page, id) local _, i = find(page, id); return hover(page.table:Row(i)) end
local function view(page, which) click(page.views[which]) end
local function has(text, want, why) T.truthy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function hasnt(text, want, why) T.falsy(string.find(text or "", want, 1, true), (why or "") .. ": no '" .. want .. "' in '" .. tostring(text) .. "'") end
-- Every text of the card's body, in order.
local function card(page)
    local out = {}
    for _, b in ipairs(page.card.body.pieces) do
        for _, k in ipairs({ "text", "label", "name", "value" }) do
            local fs = b[k]
            if type(fs) == "table" and fs.GetText and fs:IsShown() and fs:GetText() then out[#out + 1] = fs:GetText() end
        end
    end
    return table.concat(out, " | ")
end
local function goOff(page) return page.card.go.off == true end
local function args(kind) for i = #LR.state.calls, 1, -1 do if LR.state.calls[i].kind == kind then return LR.state.calls[i].args end end end
local function asked()
    local out = {}
    for _, c in ipairs(LR.state.calls) do if c.kind == "SetLFGDungeon" then out[#out + 1] = c.args[2] end end
    table.sort(out)
    return table.concat(out, " ")
end

-- Roles ---------------------------------------------------------------

T.test("lfg retail roles: ticks are the game's own, and a click saves all four", function()
    local _, page, Q = open()
    local r = page.card.roles
    T.truthy(r.TANK.active, "tank ticked"); T.truthy(r.DAMAGER.active, "damage ticked"); T.falsy(r.HEALER.active, "healer not")
    click(r.TANK)
    T.eq(table.concat({ tostring(Q.roles[1]), tostring(Q.roles[2]), tostring(Q.roles[3]), tostring(Q.roles[4]) }, " "), "false false false true")
    T.falsy(r.TANK.active, "tank off")
    click(page.card.lead)
    T.eq(Q.roles[1], true, "leader saved")
    T.eq(Q.roles[4], true, "damage kept")
    clean()
end)

T.test("lfg retail roles: a change made in the game's window shows here", function()
    local _, page, Q = open()
    Q.roles = { true, false, false, true }
    LR.Event("LFG_ROLE_UPDATE")
    T.falsy(page.card.roles.TANK.active)
    T.truthy(page.card.lead.on)
    clean()
end)

T.test("lfg retail roles: a role the class or spec can't take is gray, says why and is never sent", function()
    local _, page, Q = open({ roles = { false, true, true, true }, can = { false, false, true }, classCan = { true, false, true } })
    local r = page.card.roles
    T.falsy(r.HEALER.active, "not lit though the game has it ticked")
    has(hover(r.HEALER), "Your class may not perform this role.", "a class without the role")
    has(hover(r.TANK), "You are not specialized in this role.", "a class with it, not yet learned")
    click(r.HEALER)
    T.eq(LR.Calls("SetLFGRoles"), 0, "a click does nothing")
    click(r.DAMAGER)
    T.eq(Q.roles[3], false, "healer unticked with the next change")
    clean()
end)

T.test("lfg retail roles: locked for the picked dungeon", function()
    local _, page = open({ roleLocks = { [2747] = { [1] = { { reason_string = "Tanks need the achievement." }, { reason_id = 26, sub_reason = 22 } } } } })
    local r = page.card.roles
    T.falsy(r.TANK.active, "not lit"); T.truthy(r.TANK.lock:IsShown(), "a padlock")
    has(hover(r.TANK), "Role unavailable", "title")
    has(LR.Tip(), "Tanks need the achievement.", "the server's words")
    has(LR.Tip(), "a quest is missing", "a reason with only a code")
    click(r.TANK)
    T.eq(LR.Calls("SetLFGRoles"), 0)
    T.falsy(goOff(page), "damage still works")
    clean()
end)

T.test("lfg retail roles: locked for some of the ticked dungeons, and for all of them", function()
    local locks = { [1] = { { reason_string = "Not there." } } }
    local _, page, Q = open({ ticked = { [3192] = true, [3105] = true, [3109] = true, [3052] = true }, roleLocks = { [3109] = locks } })
    view(page, "specific")
    has(page.card.warn.text:GetText(), "Tank works for 3 of the 4.", "the box")
    T.truthy(page.card.warn:IsShown())
    T.truthy(page.card.roles.TANK.active, "still ticked")
    has(hover(page.card.roles.TANK), "Some dungeons don't allow it.", "the game's words on hover")
    has(LR.Tip(), "Not there.", "and why")
    for _, id in ipairs({ 3192, 3105, 3052 }) do Q.roleLocks[id] = locks end
    LR.Event("LFG_LOCK_INFO_RECEIVED")
    T.falsy(page.card.warn:IsShown(), "no box when every one locks it")
    T.truthy(page.card.roles.TANK.lock:IsShown(), "a padlock then")
    clean()
end)

T.test("lfg retail roles: frozen while queued, showing the roles you queued with", function()
    local _, page = open({ queued = { [2747] = true }, since = 0, queuedRoles = { true, false, false, true }, roles = { false, true, false, false } })
    local r = page.card.roles
    T.truthy(r.DAMAGER.active); T.falsy(r.TANK.active); T.truthy(page.card.lead.on)
    click(r.TANK); click(page.card.lead)
    T.eq(LR.Calls("SetLFGRoles"), 0, "clicks do nothing in the queue")
    for _, phase in ipairs({ "rolecheck", "proposal", "suspended" }) do
        LR.queue.phase = phase
        LR.Event("LFG_UPDATE")
        click(r.TANK)
        T.eq(LR.Calls("SetLFGRoles"), 0, phase)
    end
    clean()
end)

T.test("lfg retail roles: the bonus coin, gray with its role, gone in a group", function()
    local short = { [2747] = { { tank = true, healer = true, items = { { "Bag", 1, 1, "item", 9, 4 } } } } }
    local _, page, Q = open({ short = short })
    local r = page.card.roles
    T.truthy(r.TANK.coin:IsShown(), "tank"); T.truthy(r.HEALER.coin:IsShown(), "healer"); T.falsy(r.DAMAGER.coin:IsShown(), "damage")
    T.falsy(r.TANK.coin.icon:IsDesaturated()); T.truthy(r.HEALER.coin.icon:IsDesaturated(), "the role a warrior can't take")
    has(hover(r.TANK.coin), "Call to Arms: Tank")
    Q.members = { { name = "Ann", class = "MAGE" } }
    LR.Event("GROUP_ROSTER_UPDATE")
    T.falsy(r.TANK.coin:IsShown(), "not in a group")
    Q.members, Q.short = {}, { [2747] = { { tank = true } } }
    LR.Event("GROUP_ROSTER_UPDATE")
    T.falsy(r.TANK.coin:IsShown(), "nothing in it, no coin")
    clean()
end)

T.test("lfg retail roles: only a leader can offer to lead", function()
    local _, page, Q = open({ members = { { name = "Ann", class = "MAGE" } }, leader = false, roles = { true, true, false, false } })
    T.falsy(page.card.lead.on, "not ticked for a member")
    click(page.card.lead)
    T.eq(LR.Calls("SetLFGRoles"), 0)
    Q.leader = true
    LR.Event("PARTY_LEADER_CHANGED")
    T.truthy(page.card.lead.on)
    clean()
end)

-- The random list --------------------------------------------------------

T.test("lfg retail dungeons: the random rows, what waits in them, and the default pick", function()
    local _, page, Q = open()
    T.eq(page.view, "random")
    local list = rows(page, "random")
    T.eq(#list, 4)
    T.eq(list[1].text, "Random Heroic (Midnight)"); T.eq(list[1].state, "Reward waiting"); T.eq(list[1].ink, "GOOD")
    has(list[1].sub, "Midnight"); has(list[1].sub, "Heroic")
    T.eq(list[3].state, "Done today"); T.eq(list[3].ink, "LABEL")
    T.eq(list[4].state, "Locked"); T.eq(list[4].ink, "DAMAGE"); T.truthy(list[4].dim)
    T.eq(list[4].sub, "Item level too low", "why, short")
    T.eq(page.pick, 2747, "the client's best choice")
    has(tipOf(page, 2516), "item level 280 needed, you have 250", "the whole reason on hover")
    press(page, 2746)
    T.eq(page.pick, 2746)
    T.eq(page.card.title:GetText(), "Random Dungeon (Midnight)")
    local _, i = find(page, 2516)
    click(page.table:Row(i))
    T.eq(page.pick, 2746, "a locked one can't be picked")
    T.truthy(Q.requests >= 1, "asked the server for the locks")
    clean()
end)

T.test("lfg retail dungeons: a member blocks a random, hidden ones stay away", function()
    local _, page = open({ members = { { name = "Ann", class = "MAGE" }, { name = "Bob", class = "PRIEST" } },
        locks = { [2747] = { { 2, 4, 280, 240 }, { 3, 26, 22, 0 } }, [2516] = { { 1, 4, 280, 250 } }, [2746] = { { 1, 26, 30, 0 }, { 2, 26, 30, 0 } } },
        notJoinable = { [2516] = true }, best = 744 })
    T.falsy(find(page, 2516), "hidden when you can't and it says to")
    local tip = tipOf(page, 2747)
    has(tip, "Ann: item level 280 needed, has 240"); has(tip, "Bob misses a quest.")
    T.eq(find(page, 2747).state, "Locked")
    T.eq(LR.Tip and select(2, string.gsub(tipOf(page, 2746), "Not open yet.", "")), 1, "a time lock is said once for all")
    T.eq(page.pick, 744)
    clean()
end)

T.test("lfg retail dungeons: a pick that locks moves on, a pick of your own stays", function()
    local _, page, Q = open()
    press(page, 2746)
    LR.Event("LFG_UPDATE_RANDOM_INFO")
    T.eq(page.pick, 2746, "yours")
    Q.locks[2746] = { { 1, 2, 0, 0 } }
    LR.Event("LFG_UPDATE_RANDOM_INFO")
    T.eq(page.pick, 2747)
    Q.randoms, Q.best = {}, nil
    LR.Event("LFG_UPDATE_RANDOM_INFO")
    T.eq(page.view, "specific", "no random at all")
    clean()
end)

T.test("lfg retail dungeons: no random open to you shows the specific ones", function()
    local _, page = open({ randoms = {} })
    T.eq(page.pick, nil, "nothing to pick")
    T.eq(page.view, "specific")
    clean()
end)

T.test("lfg retail dungeons: the card tells the rewards", function()
    local _, page, Q = open({ pays = { [2747] = { 3, true } } })
    local text = card(page)
    has(text, "Satchel of Goods"); has(text, "Season Currency"); has(text, "15"); has(text, "41"); has(text, "3 more this week")
    Q.rewards[2747].bonus = nil
    table.insert(Q.rewards[2747], { "Secret Extra", 1, 1, "item", 7, 4, bonus = true })
    Q.capped, Q.pays = 3008, { [2747] = { 1, false } }
    LR.Event("LFG_LOCK_INFO_RECEIVED")
    hasnt(card(page), "Secret Extra", "the game doesn't list it")
    has(card(page), "1 more today")
    local currency
    for _, b in ipairs(page.card.body.pieces) do if b.name and b.name:GetText() == "Season Currency" then currency = b end end
    local r, g = currency.value:GetTextColor()
    T.near(r, DaylightUI.Style.INK.BAD[1], 0.01, "red over the cap"); T.near(g, DaylightUI.Style.INK.BAD[2], 0.01)
    T.eq(hover(currency), "reward 2747 2", "the game's own tooltip")
    press(page, 2746)
    has(card(page), "Experience")
    has(card(page), "1,200")
    clean()
end)

T.test("lfg retail dungeons: a currency box shows as the box", function()
    local _, page = open({ container = 3008 })
    has(card(page), "Box of Season Currency")
    clean()
end)

T.test("lfg retail dungeons: bonus rewards for a ticked short role only, and not in a group", function()
    local bag = { "Tank Bag", 1, 1, "item", 9, 4 }
    local _, page, Q = open({ short = { [2747] = { { tank = true, items = { bag } } } } })
    has(card(page), "Tank Bag")
    has(string.upper(card(page)), "TANK BONUS")
    for _, b in ipairs(page.card.body.pieces) do
        if b.name and b.name:GetText() == "Tank Bag" then T.eq(hover(b), "bonus 2747 1 1") end
    end
    click(page.card.roles.TANK)
    hasnt(card(page), "Tank Bag", "role unticked")
    click(page.card.roles.TANK)
    has(card(page), "Tank Bag")
    Q.members = { { name = "Ann", class = "MAGE" } }
    LR.Event("GROUP_ROSTER_UPDATE")
    hasnt(card(page), "Tank Bag", "in a group")
    clean()
end)

T.test("lfg retail dungeons: what a random holds, and the bosses already looted", function()
    local _, page = open({ bosses = { [2747] = { { "Fang", true }, { "Claw", false } } } })
    has(find(page, 2747).sub, "1 of 2 bosses looted", "on the row")
    local seen = 0
    for _, b in ipairs(page.card.body.pieces) do
        local label = b.label and b.label:GetText()
        if label == "Dungeons in it" then
            seen = seen + 1
            T.eq(b.value:GetText(), "3")
            local tip = hover(b)
            has(tip, "Altar of Fangs"); has(tip, "Level 90"); has(tip, "ui-lock", "a padlock on the locked one")
        elseif label == "Bosses looted" then
            seen = seen + 1
            T.eq(b.value:GetText(), "1 / 2")
            has(hover(b), "Fang")
            has(LR.Tip(), "Claw")
        end
    end
    T.eq(seen, 2)
    press(page, 744)
    has(card(page), "An older dungeon at its old level.")
    clean()
end)

-- The lists to pick from ----------------------------------------------------

T.test("lfg retail dungeons: tick one, a whole group, none", function()
    local _, page, Q = open()
    view(page, "specific")
    T.eq(#rows(page, "group"), 2, "two groups, no followers")
    T.falsy(find(page, 3190), "a follower dungeon")
    press(page, 3192)
    T.eq(Q.ticked[3192], true, "saved by the client")
    T.eq(find(page, 3192).on, true)
    T.eq(find(page, HEROIC).count, "1 / 5", "the locked one doesn't count")
    T.eq(page.card.title:GetText(), "Altar of Fangs")
    local _, i = find(page, HEROIC)
    click(page.table:Row(i).all)
    T.eq(find(page, HEROIC).count, "5 / 5")
    T.falsy(Q.ticked[3057], "not the locked one")
    T.eq(page.card.title:GetText(), "5 dungeons picked")
    click(page.table:Row(i).all)
    T.eq(find(page, HEROIC).count, "0 / 5", "the same words untick")
    clean()
end)

T.test("lfg retail dungeons: collapsed ticks still queue", function()
    local _, page, Q = open({ ticked = { [3192] = true, [3191] = true } })
    view(page, "specific")
    press(page, HEROIC)
    T.eq(Q.collapsed[HEROIC], true, "saved by the client")
    T.falsy(find(page, 3192), "put away")
    T.eq(find(page, HEROIC).count, "1 / 5", "still counted")
    click(page.card.go)
    T.eq(asked(), "3191 3192")
    T.eq(LR.Calls("JoinLFG"), 1); T.eq(LR.Calls("ClearAllLFGDungeons"), 1)
    press(page, HEROIC)
    T.truthy(find(page, 3192), "back")
    clean()
end)

T.test("lfg retail dungeons: locked rows, and the ones the game leaves out", function()
    local _, page, Q = open({ members = { { name = "Ann", class = "MAGE" } }, ticked = { [3105] = true, [3057] = true, [3192] = true },
        locks = { [3057] = { { 1, 4, 280, 250 } }, [3105] = { { 2, 26, 22, 0 } }, [3109] = { { 1, 10 } }, [3052] = { { 1, 2 } } }, hidden = { [3052] = true } })
    view(page, "specific")
    T.eq(find(page, 3057).state, "Item level too low"); T.truthy(find(page, 3057).lock)
    T.falsy(find(page, 3109), "the other faction's"); T.falsy(find(page, 3052), "hidden by the server")
    local tip = tipOf(page, 3105)
    has(tip, "You can't queue for this dungeon."); has(tip, "Ann misses a quest.")
    press(page, 3057)
    T.eq(Q.ticked[3057], true, "a click on a locked row changes nothing")
    click(page.card.go)
    T.eq(asked(), "3192", "a ticked one that got locked isn't asked for")
    clean()
end)

T.test("lfg retail dungeons: outside your level or expansion a locked one isn't listed", function()
    local locks = {}
    for _, id in ipairs({ 3192, 3105, 3109, 3052, 3091, 3057 }) do locks[id] = { { 1, 2 } } end
    local _, page = open({ locks = locks }, { level = 60 })
    view(page, "specific")
    T.falsy(find(page, HEROIC), "a group with nothing left goes too")
    T.truthy(find(page, NORMAL))
    clean()
end)

T.test("lfg retail dungeons: follower dungeons, New until seen, off with the reason", function()
    local _, page, Q = open()
    local b = page.views.follower
    T.truthy(b.new:IsShown(), "New")
    hover(b)
    T.falsy(b.new:IsShown()); T.eq(Q.seenFollower, true, "told the game")
    view(page, "follower")
    T.truthy(find(page, 3190)); T.falsy(find(page, 3192))
    has(card(page), "Go in with followers.")
    press(page, 3190)
    click(page.card.go)
    T.eq(asked(), "3190")

    local _, page2 = open({ seenFollower = true, locks = { [3190] = { { 1, 2 } }, [3075] = { { 1, 4, 1, 2 } } } })
    T.falsy(page2.views.follower.new:IsShown())
    T.truthy(page2.views.follower.off)
    has(hover(page2.views.follower), "level too low", "the first one's reason")
    clean()
end)

T.test("lfg retail dungeons: a follower tick isn't asked for from the other list", function()
    local _, page = open({ ticked = { [3190] = true, [3192] = true } })
    view(page, "specific")
    click(page.card.go)
    T.eq(asked(), "3192")
    clean()
end)

T.test("lfg retail dungeons: while queued the ticks show the queue and can't change", function()
    local _, page, Q = open({ ticked = { [3192] = true }, queued = { [3105] = true, [3109] = true }, since = 0 })
    view(page, "specific")
    T.falsy(find(page, 3192).on); T.eq(find(page, 3105).on, true); T.eq(find(page, 3109).on, true)
    press(page, 3192)
    T.eq(Q.ticked[3192], true, "unchanged")
    clean()
end)

-- The button ---------------------------------------------------------------

T.test("lfg retail dungeons: the button's words and its clock", function()
    local R, page, Q = open()
    local go = page.card.go
    T.eq(go.text:GetText(), "Find Group")
    click(go)
    T.eq(asked(), "2747")
    Q.since = GetTime() - 252
    LR.Event("LFG_UPDATE")
    T.eq(go.text:GetText(), "Leave Queue  ·  4:12")
    T.eq(find(page, 2747).state, "Queued  ·  4:12")
    has(R.frame.sub:GetText(), "Queued for Random Heroic (Midnight)  ·  4:12")
    T.eq(R.rail.rows.dungeons.spec.value.text, "4:12")
    click(go)
    T.eq(LR.Calls("LeaveLFG"), 1)
    T.eq(go.text:GetText(), "Find Group")
    hasnt(R.frame.sub:GetText(), "Queued")
    T.eq(R.rail.rows.dungeons.spec.value, nil)
    Q.members = { { name = "Ann", class = "MAGE" } }
    LR.Event("GROUP_ROSTER_UPDATE")
    T.eq(go.text:GetText(), "Join as Party")
    clean()
end)

T.test("lfg retail dungeons: queued for several says how many", function()
    local R = open({ queued = { [3105] = true, [3109] = true }, since = 0 })
    has(R.frame.sub:GetText(), "Queued for 2 dungeons")
    clean()
end)

T.test("lfg retail dungeons: the clock runs only while the window is open and you're queued", function()
    local R, _, Q = open()
    local Queue = R.Queue
    T.falsy(Queue.ticker, "not queued, no clock")
    Q.queued, Q.since = { [2747] = true }, GetTime()
    LR.Event("LFG_UPDATE")
    T.truthy(Queue.ticker, "queued")
    R.Close()
    LR.Settle()
    Queue.Tick()
    T.falsy(Queue.ticker, "closed")
    LR.Key("dungeons")
    T.truthy(Queue.ticker, "open again")
    clean()
end)

T.test("lfg retail dungeons: why the button is off, in the game's order", function()
    local _, page, Q = open({ members = { { name = "Ann", class = "MAGE" } }, leader = false, roles = { false, false, false, false },
        cross = "no", plunder = true })
    local function why(event) LR.Event(event or "LFG_UPDATE"); return goOff(page) and page.card.reason:GetText() or "on" end
    T.eq(why(), "You're queued for Plunderstorm.")
    Q.plunder = false
    EventRegistry:TriggerEvent("LobbyMatchmaker.UpdateQueueState")
    LR.Settle(3)
    T.eq(page.card.reason:GetText(), "You can't use the picked role.", "follows the game's own signal")
    Q.roles[2] = true
    LR.state.listed = true
    T.eq(why("LFG_LIST_ACTIVE_ENTRY_UPDATE"), "You can't do that while listed.")
    LR.state.listed = false
    T.eq(why("LFG_LIST_ACTIVE_ENTRY_UPDATE"), "Not with both factions.")
    Q.cross = "full"
    T.eq(why(), "Both factions need a full group.")
    Q.cross = nil
    T.eq(why(), "You are not the party leader")
    Q.finder = 2747
    T.eq(why(), "on", "in a finder's group anyone may")
    Q.finder, Q.leader = nil, true
    Q.D[2747].need = 5
    T.eq(why(), "You need 5 players.")
    Q.D[2747].need = 2
    T.eq(why(), "on")
    clean()
end)

T.test("lfg retail dungeons: nothing ticked, several with both factions, no role left for one", function()
    local _, page, Q = open({ cross = nil })
    view(page, "specific")
    T.truthy(goOff(page)); T.eq(page.card.reason:GetText(), "Tick at least one dungeon.")
    click(page.card.go)
    T.eq(LR.Calls("JoinLFG"), 0)
    Q.cross = "no"
    press(page, 3192); press(page, 3105)
    T.eq(page.card.reason:GetText(), "One of them isn't for both factions.")
    Q.cross, Q.roleLocks = nil, { [3105] = { [1] = { {} }, [3] = { {} } } }
    LR.Event("LFG_LOCK_INFO_RECEIVED")
    T.eq(page.card.reason:GetText(), "You can't use the picked role.", "one of the ticked takes none of your roles")
    clean()
end)

T.test("lfg retail dungeons: leaving works whatever else is wrong, but not once a group is found", function()
    local _, page, Q = open({ queued = { [2747] = true }, since = 0, deserter = 9999999, ticked = {} })
    view(page, "specific")
    T.falsy(goOff(page), "nothing ticked, deserter: leaving still works")
    Q.phase = "rolecheck"
    LR.Event("LFG_ROLE_CHECK_SHOW")
    T.eq(page.card.go.text:GetText(), "Leave Queue"); T.falsy(goOff(page))
    Q.phase = "suspended"
    LR.Event("LFG_UPDATE")
    T.falsy(goOff(page))
    Q.phase = "proposal"
    LR.Event("LFG_PROPOSAL_UPDATE")
    T.truthy(goOff(page), "the game's ready check answers that")
    clean()
end)

-- Moments ----------------------------------------------------------------------

T.test("lfg retail dungeons: deserter counts down over every list, a cooldown only over randoms", function()
    local _, page, Q = open()
    Q.deserter = GetTime() + 90
    LR.Event("LFG_COOLDOWNS_UPDATED")
    T.truthy(page.moment:IsShown())
    has(page.moment.title:GetText(), "You left a group early.")
    T.eq(page.moment.time:GetText(), "90 sec")
    T.truthy(goOff(page))
    view(page, "specific")
    T.truthy(page.moment:IsShown(), "the picked list too")
    Q.deserter, Q.cooldown = nil, GetTime() + 30
    LR.Event("LFG_COOLDOWNS_UPDATED")
    T.falsy(page.moment:IsShown(), "a random's cooldown doesn't touch your own pick")
    view(page, "random")
    T.truthy(page.moment:IsShown())
    Q.cooldown = GetTime() - 1
    LR.queue.cooldown = nil
    LR.Event("LFG_COOLDOWNS_UPDATED")
    T.falsy(page.moment:IsShown(), "over")
    T.falsy(goOff(page))
    clean()
end)

T.test("lfg retail dungeons: the time running out clears the page by itself", function()
    local R, page, Q = open()
    Q.cooldown = GetTime() + 2
    LR.Event("LFG_COOLDOWNS_UPDATED")
    T.truthy(page.moment:IsShown()); T.truthy(R.Queue.ticker, "a clock runs")
    local later = GetTime() + 5
    _G.GetTime = function() return later end
    R.Queue.Tick()
    LR.Settle()
    T.falsy(page.moment:IsShown())
    clean()
end)

T.test("lfg retail dungeons: a holiday boss can still be picked on cooldown", function()
    local _, page, Q = open({ randoms = { 2747, 285 }, cooldown = 9999999 })
    T.falsy(page.moment:IsShown(), "the list stays, one of them works")
    T.truthy(goOff(page))
    has(page.card.reason:GetText(), "You joined a random dungeon a moment ago.")
    press(page, 285)
    T.falsy(goOff(page), "not held by the cooldown")
    has(card(page), "He rides again."); T.truthy(Q)
    clean()
end)

T.test("lfg retail dungeons: the party's names on the cooldown page", function()
    local _, page = open({ members = { { name = "Ann", class = "MAGE", deserter = true }, { name = "Bob", class = "PRIEST" }, { name = "Cid", class = "ROGUE", cooldown = true } } })
    T.truthy(page.moment:IsShown())
    has(page.moment.title:GetText(), "Someone in your party left a group early.")
    local text = page.moment.who:GetText()
    has(text, "Ann"); has(text, "Deserter"); has(text, "Bob"); has(text, "Ready"); has(text, "Cid"); has(text, "On Cooldown")
    T.falsy(page.moment.time:IsShown())
    clean()
end)

T.test("lfg retail dungeons: find more people, offered on opening the page only", function()
    local R, page, Q = open({ backfill = { "Voidscar Arena", 3109 }, finder = 3109 })
    T.truthy(page.moment:IsShown())
    T.eq(page.moment.title:GetText(), "Find more people for Voidscar Arena?")
    click(page.moment.yes)
    T.eq(LR.Calls("PartyLFGStartBackfill"), 1)
    T.falsy(page.moment:IsShown())

    R, page, Q = open({ backfill = { "Voidscar Arena", 3109 }, finder = 3109 })
    click(page.moment.no)
    T.falsy(page.moment:IsShown(), "not now")
    LR.Event("GROUP_ROSTER_UPDATE")
    T.falsy(page.moment:IsShown(), "stays away while you look at the page")
    R.Close(); LR.Settle()
    LR.Key("dungeons")
    T.truthy(page.moment:IsShown(), "asked again next time")
    R.Close(); LR.Settle()

    R, page, Q = open({ finder = 3109 })
    Q.backfill = { "Voidscar Arena", 3109 }
    LR.Event("GROUP_ROSTER_UPDATE")
    T.falsy(page.moment:IsShown(), "never over a page you're using")
    clean()
end)

-- Ways in ---------------------------------------------------------------------

T.test("lfg retail dungeons: an NPC and the adventure guide pick for you", function()
    local R, page, Q = open({ ticked = { [3105] = true } })
    R.Close(); LR.Settle()
    LR.Event("LFG_OPEN_FROM_GOSSIP", 2746)
    T.eq(page.view, "random"); T.eq(page.pick, 2746)
    R.Close(); LR.Settle()
    LR.Event("LFG_OPEN_FROM_GOSSIP", 3192)
    T.eq(page.view, "specific"); T.eq(Q.ticked[3105], true, "an NPC changes no ticks")
    R.Close(); LR.Settle()
    LR.Event("AJ_DUNGEON_ACTION", 3192)
    T.eq(page.view, "specific")
    T.falsy(Q.ticked[3105]); T.eq(Q.ticked[3192], true, "the guide's one alone")
    T.eq(find(page, 3192).on, true)
    clean()
end)

T.test("lfg retail dungeons: closed, nothing is redrawn or asked for", function()
    local R, page, Q = open()
    R.Close(); LR.Settle()
    local filled, asks = 0, Q.requests
    local was = page.table.SetRows
    page.table.SetRows = function(...) filled = filled + 1; return was(...) end
    for _, e in ipairs({ "LFG_UPDATE", "LFG_LOCK_INFO_RECEIVED", "GROUP_ROSTER_UPDATE", "PLAYER_AVG_ITEM_LEVEL_UPDATE", "LFG_UPDATE_RANDOM_INFO" }) do LR.Event(e) end
    T.eq(filled, 0); T.eq(Q.requests, asks)
    LR.Key("dungeons")
    T.truthy(filled >= 1, "drawn on opening"); T.truthy(Q.requests > asks)
    asks = Q.requests
    LR.Event("PLAYER_AVG_ITEM_LEVEL_UPDATE")
    T.truthy(Q.requests > asks, "new gear, new locks")
    clean()
end)

T.test("lfg retail dungeons: a burst of events draws once", function()
    local _, page = open()
    local filled, was = 0, page.table.SetRows
    page.table.SetRows = function(...) filled = filled + 1; return was(...) end
    for _ = 1, 40 do stub.FireEvent("LFG_UPDATE"); stub.FireEvent("GROUP_ROSTER_UPDATE") end
    LR.Settle(3)
    T.truthy(filled <= 1, filled .. " fills")
    clean()
end)

T.test("lfg retail dungeons: names the server hasn't sent yet, then has", function()
    local _, page, Q = open()
    Q.rewards[2747][1][1] = nil
    LR.Event("LFG_LOCK_INFO_RECEIVED")
    clean()
    Q.rewards[2747][1][1] = "Satchel of Goods"
    LR.Event("GET_ITEM_INFO_RECEIVED", 5001, true)
    has(card(page), "Satchel of Goods")
    clean()
end)
