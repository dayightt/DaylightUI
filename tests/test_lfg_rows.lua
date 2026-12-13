local stub = require("stub")
local LW = require("lfgworld")

-- The group finder's Find a group rows: person first, one button at the end (Ask to
-- Join on a group, Invite on a player listed alone), friends' and guild members'
-- marks, and the notice that stands in for the list in a boss fight.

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

-- Opens Find a group on the sample's listings.
local function find(spec)
    local ns = load(spec)
    open(ns)
    tab(ns, "find")
    return ns
end

local function rows(ns)
    local out = {}
    for _, b in ipairs(ns.Browse.page.stack.used) do
        if b:IsShown() and b.spec and b.spec.kind == "group" then out[#out + 1] = b end
    end
    return out
end

-- The row of one listing, by its id.
local function rowOf(ns, id)
    for _, b in ipairs(rows(ns)) do if b.spec.result.id == id then return b end end
end

local function bare(s) return ((s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function color(fs) local r, g, b = fs:GetTextColor(); return { r, g, b } end

local function tint(tex) local r, g, b = tex:GetVertexColor(); return { r, g, b } end

local function ends(path, file) return type(path) == "string" and path:sub(-#file) == file end

-- GameTooltip's lines, as text.
local function recordTips()
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local tip = GameTooltip
    tip.lines = {}
    tip.AddLine = function(self, t) self.lines[#self.lines + 1] = tostring(t) end
    tip.AddDoubleLine = function(self, l, r) self.lines[#self.lines + 1] = tostring(l) .. " = " .. tostring(r) end
    return tip
end

-- The sample with changes to some listings (by id), and more listings after it.
local function sample(changes, more)
    local list = LW.Sample()
    for _, r in ipairs(list) do
        for k, v in pairs((changes or {})[r.id] or {}) do r[k] = v end
    end
    for _, r in ipairs(more or {}) do list[#list + 1] = r end
    return list
end

-- Your own listing, as the client has it.
local function listed(style)
    LW.state.entry = { activityIDs = { 798 }, comment = "", newPlayerFriendly = false, generalPlaystyle = style or 1 }
end

-- Rows

T.test("lfg: a group row leads with its leader, then one tan line", function()
    local ns = find()
    local Style, Hex = DaylightUI.Style, DaylightUI.Win.Parts.Hex
    local row = rowOf(ns, 17)
    T.eq(bare(row.name:GetText()), "Gorrak Stonefist", "the leader first")
    T.truthy(row.name:GetText():find(Hex({ Style.ClassTextColor("WARRIOR") }), 1, true), "in their class color")
    T.near(select(2, row.name:GetFont()) / select(2, row.sub:GetFont()), Style.SIZE.head / Style.SIZE.small, 0.01,
        "the name at the heading size, the line under it small")
    T.eq(row.level:GetText(), "15", "the level beside the name")
    T.rgb(color(row.level), Style.INK.LABEL, "in tan")
    T.near(select(2, row.level:GetFont()) / select(2, row.sub:GetFont()), 1, 0.01, "as small as the line under it")
    local p, rel, rp, x = row.level:GetPoint(1)
    T.eq(p, "BOTTOMLEFT"); T.eq(rel, row.name); T.eq(rp, "BOTTOMRIGHT"); T.eq(x, ns.Rows.LEVEL_GAP, "6 px after the name")
    local sub = row.sub:GetText()
    T.eq(bare(sub), "Ragefire Chasm · Westfall · Relaxed", "dungeon, zone and playstyle on one line")
    T.rgb(color(row.sub), Style.INK.LABEL, "the line in tan")
    local _, codes = sub:gsub("|c", "")
    T.eq(codes, 1, "one colored word: " .. sub)
    T.truthy(sub:find(Hex(Style.INK.GOOD) .. "Relaxed|r", 1, true), "the playstyle keeps its color")
    p, rel, rp = row.sub:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, row.name); T.eq(rp, "BOTTOMLEFT", "under the name")
    T.eq(select(4, row.name:GetPoint(1)), 8, "the name starts 8 px in, no empty room before it")
    T.eq(ns.Rows.STRIP, nil, "no strip left for a rating mark")
    -- A player listed alone looks the same.
    local solo = rowOf(ns, 19)
    T.eq(bare(solo.name:GetText()), "Sela")
    T.eq(bare(solo.sub:GetText()), "Wailing Caverns · The Barrens")
    -- Your own says so first.
    listed(2)
    ns.Browse.Render(nil, true)
    local mine
    for _, b in ipairs(rows(ns)) do if b.spec.result.mine then mine = b end end
    T.truthy(mine, "your listing is shown")
    T.eq(bare(mine.sub:GetText()):sub(1, #"Your listing · "), "Your listing · ", bare(mine.sub:GetText()))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the role badges sit in one column whatever the row's text", function()
    local long = { id = 30, activityIDs = { 799 }, age = 5, comment = "a long note that runs and runs past where the badges are",
        generalPlaystyle = 3, members = {
            { name = "Bartholomew Thunderstrike-Silvermoon Highlands of the Eastern Kingdoms", classFilename = "PALADIN", level = 16, assignedRole = "TANK",
              areaName = "The Stonetalon Mountains and the long road south" } } }
    local ns = find({ results = sample(nil, { long }) })
    listed(1)
    ns.Browse.Render(nil, true)
    local right = -ns.Rows.ColumnRight()
    T.eq(right, -(ns.Rows.ACTION_INSET + ns.Rows.ACTION_W + 8), "8 px left of the button")
    local seen, without = 0, 0
    for _, b in ipairs(rows(ns)) do
        local edge
        for _, badge in ipairs(b.badges) do
            if badge:IsShown() then
                local _, _, _, x = badge:GetPoint(1)
                edge = edge and math.max(edge, x) or x
            end
        end
        if edge then
            T.eq(edge, right, bare(b.name:GetText()) .. ": the badges end at the column's edge")
            seen = seen + 1
            if not b.action:IsShown() then without = without + 1 end
        end
        T.eq(select(4, b.sub:GetPoint(2)), right - ns.Rows.BADGE_COL - ns.Rows.TEXT_GAP,
            bare(b.name:GetText()) .. ": the line stops before the column")
    end
    T.truthy(seen >= 4, "every row's badges: " .. seen)
    T.truthy(without >= 1, "your own row, with no button, too")
    T.eq(ns.Rows.BADGE_COL, ns.Rows.BADGES * DaylightUI.Widgets.ROLE + (ns.Rows.BADGES - 1) * ns.Rows.BADGE_GAP, "five badges, 2 px apart")
    -- The long name is cut before the column, its level still beside it.
    local b = rowOf(ns, 30)
    local w = b.name:GetWidth()
    T.truthy(w > 0, "cut to a width")
    local level = b.level:GetStringWidth()
    T.truthy(b.nameX + w + ns.Rows.LEVEL_GAP + level <= b:GetWidth() + right - ns.Rows.BADGE_COL - ns.Rows.TEXT_GAP + 0.5,
        "name and level end before the badges")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a note sits on its own line behind the note icon", function()
    local ns = find()
    local Style = DaylightUI.Style
    local row, quiet = rowOf(ns, 17), rowOf(ns, 18)
    T.eq(row.note:GetText(), "need dps")
    T.truthy(row.note:IsShown() and row.noteIcon:IsShown(), "the note and its icon")
    T.truthy(ends(row.noteIcon:GetTexture(), "ui-note.png"), tostring(row.noteIcon:GetTexture()))
    T.eq(row.noteIcon:GetWidth(), ns.Rows.NOTE_ICON)
    T.rgb(tint(row.noteIcon), Style.INK.LABEL, "the icon in tan")
    T.rgb(color(row.note), Style.INK.TEXT, "the note in soft white")
    -- Under the tan line, on a line of its own: both of the note's points share one
    -- height (a point on the row's middle would lift it onto the line above).
    local _, _, _, _, iconY = row.noteIcon:GetPoint(1)
    local p, rel, rp = row.note:GetPoint(1)
    T.eq(p, "LEFT"); T.eq(rel, row.noteIcon); T.eq(rp, "RIGHT", "behind the icon")
    local p2, rel2, rp2, _, y2 = row.note:GetPoint(2)
    T.eq(p2, "RIGHT"); T.eq(rel2, row); T.eq(rp2, "TOPRIGHT")
    T.eq(y2, iconY, "the note's right end at the icon's height")
    T.eq(row:GetHeight(), ns.Rows.GROUP_NOTE)
    T.falsy(quiet.note:IsShown() or quiet.noteIcon:IsShown(), "no note, no line")
    T.eq(quiet:GetHeight(), ns.Rows.GROUP)
end)

T.test("lfg: the tooltip tells the listing's age and count", function()
    local ns = find()
    local tip = recordTips()
    local row = rowOf(ns, 17)
    T.eq(row.age:GetText(), "", "no age on the row")
    T.falsy(row.value:IsShown() and row.value:GetText() ~= "", "no count on the row")
    row:GetScript("OnEnter")(row)
    local text = bare(table.concat(tip.lines, "\n"))
    T.truthy(text:find("Listed = just now", 1, true), text)
    T.truthy(text:find("Players = 3 / 5", 1, true), "three of five: " .. text)
    tip = recordTips()
    local solo = rowOf(ns, 18)
    solo:GetScript("OnEnter")(solo)
    text = bare(table.concat(tip.lines, "\n"))
    T.truthy(text:find("Listed = 20 min", 1, true), text)
    T.falsy(text:find("Players =", 1, true), "a player alone has no count: " .. text)
end)

T.test("lfg: a group that welcomes newcomers shows the newcomer icon after the level", function()
    local ns = find({ results = sample({ [17] = { newPlayerFriendly = true } }) })
    local row = rowOf(ns, 17)
    T.truthy(row.newcomer:IsShown(), "the icon")
    T.eq(row.newcomer:GetAtlas(), "newplayerchat-chaticon-newcomer", "the game's own")
    T.eq(row.newcomer:GetWidth(), 14); T.eq(row.newcomer:GetHeight(), 14)
    local p, rel, rp = row.newcomer:GetPoint(1)
    T.eq(p, "LEFT"); T.eq(rel, row.level, "after the level"); T.eq(rp, "RIGHT")
    T.falsy(rowOf(ns, 18).newcomer:IsShown(), "not on the others")
end)

T.test("lfg: your own delisted row leaves the list, another's stays dimmed", function()
    local mine = { id = 99, activityIDs = { 798 }, age = 300, comment = "", hasSelf = true, isDelisted = true, generalPlaystyle = 1,
        members = { { name = "Sunwalker", classFilename = "SHAMAN", level = 14, assignedRole = "DAMAGER" } } }
    local ns = load({ results = sample({ [17] = { isDelisted = true } }, { mine }) })
    open(ns)
    listed(1)   -- listed again since: the old one is still in the search
    tab(ns, "find")
    T.isnil(rowOf(ns, 99), "your delisted listing is gone")
    local yours = rowOf(ns, "mine")
    T.truthy(yours, "your listing now shows once, read from the listing itself")
    local other = rowOf(ns, 17)
    T.truthy(other, "another's delisted group stays")
    T.eq(other:GetAlpha(), 0.5, "dimmed")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The action button

T.test("lfg: a group row has a speech bubble that asks to join, a solo row a plus that invites", function()
    local ns = find()
    local Say = ns.Say
    local asked, invited = {}, {}
    local ask, invite = Say.Ask, Say.Invite
    Say.Ask = function(r, done) asked[#asked + 1] = r.id; if done then done() end end
    Say.Invite = function(r, done) invited[#invited + 1] = r.id; if done then done() end end
    local group, solo = rowOf(ns, 17), rowOf(ns, 18)
    T.truthy(group.action:IsShown(), "a button on the group")
    T.truthy(ends(group.action.icon:GetTexture(), "ui-chat.png"), "a speech bubble")
    T.eq(group.spec.action.tip, "Ask to Join")
    T.eq(group.spec.action.desc(), Say.Preview(group.spec.result), "its tooltip shows the words that will be sent")
    T.truthy(ends(solo.action.icon:GetTexture(), "ui-plus.png"), "a plus on a player alone")
    T.eq(solo.spec.action.tip, "Invite")
    T.eq(group.action:GetWidth(), ns.Rows.ACTION_W)
    local p, rel, rp, x = group.action:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(rel, group); T.eq(rp, "TOPRIGHT"); T.eq(x, -ns.Rows.ACTION_INSET, "at the row's right end")
    stub.Key(function() group.action:Click() end)
    T.eq(table.concat(asked, ","), "17", "asks that group")
    T.isnil(ns.Browse.open, "the click doesn't open the card")
    stub.Key(function() solo.action:Click() end)
    T.eq(table.concat(invited, ","), "18", "invites that player")
    Say.Ask, Say.Invite = ask, invite
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: your own row and a delisted row have no action button", function()
    local ns = load({ results = sample({ [19] = { isDelisted = true } }) })
    open(ns)
    listed(1)
    tab(ns, "find")
    local yours = rowOf(ns, "mine")
    T.truthy(yours, "your listing")
    T.falsy(yours.action:IsShown(), "none on yours")
    T.falsy(rowOf(ns, 19).action:IsShown(), "none on one no longer listed")
    T.truthy(rowOf(ns, 17).action:IsShown(), "the others keep theirs")
end)

T.test("lfg: the plus is off when you cannot invite", function()
    local ns = find()
    local invited = 0
    local invite = ns.Say.Invite
    ns.Say.Invite = function() invited = invited + 1 end
    T.falsy(rowOf(ns, 18).action.off, "alone: you may invite")
    LW.Group(3, false)   -- in a group you don't lead
    frame(3)
    local solo = rowOf(ns, 18)
    T.truthy(solo.action:IsShown(), "still there")
    T.truthy(solo.action.off, "but off")
    stub.Key(function() solo.action:Click() end)
    T.eq(invited, 0, "an off plus does nothing")
    LW.Group(3, true)
    frame(3)
    T.falsy(rowOf(ns, 18).action.off, "leading: on again")
    ns.Say.Invite = invite
end)

T.test("lfg: an asked group shows a check", function()
    local ns = find()
    local Style = DaylightUI.Style
    local row = rowOf(ns, 17)
    T.falsy(row.action.check:IsShown() and row.action.check:GetAlpha() > 0, "not asked yet")
    local was = ns.Say.Asked
    ns.Say.Asked = function(id) return id == 17 end
    ns.Browse.Render(nil, true)
    row = rowOf(ns, 17)
    T.truthy(row.action.check:IsShown(), "the check comes in")
    T.truthy(row.action.check:GetAlpha() < 1, "fading, not popping")
    frame(20)
    T.eq(row.action.check:GetAlpha(), 1, "the check")
    T.eq(row.action.icon:GetAlpha(), 0, "the bubble gone")
    T.rgb(tint(row.action.check), Style.INK.GOOD, "in the good color")
    T.eq(row.spec.action.tip, "Asked")
    T.falsy(rowOf(ns, 18).action.check:IsShown(), "only the asked one")
    ns.Say.Asked = was
end)

T.test("lfg: on a controller the action button can be reached", function()
    local ns = find()
    local asked = 0
    local ask = ns.Say.Ask
    ns.Say.Ask = function() asked = asked + 1 end
    local row = rowOf(ns, 17)
    local act = row.action
    -- The D-pad stops on every shown Button by itself; nothing may skip this one.
    T.eq(act:GetObjectType(), "Button")
    T.truthy(act:IsVisible() and act:IsMouseEnabled(), "a stop")
    T.eq(act:GetParent(), row, "inside the row, in the list's scroll frame")
    stub.Key(function() act:Click() end)   -- A
    T.eq(asked, 1, "A asks")
    T.truthy(row.spec.onMenu, "Y still opens the row's menu")
    ns.Say.Ask = ask
end)

-- The boss fight

local function note(ns)
    local n = ns.Browse.page.note
    return n:IsShown() and n:GetText() or nil
end

T.test("lfg: in a boss fight the list shows one notice, no rows and no error", function()
    local ns = find()
    T.eq(#rows(ns), 3)
    LW.BossFight(true)
    frame(5)
    T.eq(#rows(ns), 0, "no rows")
    T.eq(note(ns), "Listings are hidden during a boss fight.")
    local fs = ns.Browse.page.note
    T.rgb(color(fs), DaylightUI.Style.INK.LABEL)
    -- A listing changes mid-fight, and the window opens again: still the notice.
    LW.Update(17, { comment = "now" })
    frame(5)
    T.eq(#rows(ns), 0)
    ns.Window.Close()
    frame(20)
    open(ns)
    tab(ns, "find")   -- searching again in the fight answers secrets too
    T.eq(#rows(ns), 0, "still none")
    T.eq(note(ns), "Listings are hidden during a boss fight.")
    LW.BossFight(false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the notice goes when the fight ends", function()
    local ns = find()
    LW.BossFight(true)
    frame(5)
    T.eq(note(ns), "Listings are hidden during a boss fight.")
    local searches = #LW.Calls("Search")
    LW.BossFight(false)
    frame(5)
    T.eq(#LW.Calls("Search"), searches, "never searched without a click: the client's own results are read again")
    T.eq(#rows(ns), 3, "the listings are back")
    T.isnil(note(ns), "the notice is gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a search with no answer after 15 s says the search failed", function()
    local ns = load()
    open(ns)
    local fire = stub.FireEvent
    stub.FireEvent = function(e, ...) if e ~= "LFG_LIST_SEARCH_RESULTS_RECEIVED" then return fire(e, ...) end end
    -- The fake game's timers run on the next frame whatever their delay, so the
    -- 15 s ones are held here and run when that time has passed.
    local after, held = C_Timer.After, {}
    C_Timer.After = function(s, fn) if s >= 15 then held[#held + 1] = fn else after(s, fn) end end
    tab(ns, "find")
    stub.FireEvent = fire
    C_Timer.After = after
    T.eq(ns.Browse.TIMEOUT, 15, "LFG Forever's wait")
    frame(3)
    T.truthy(ns.Browse.searching, "still waiting")
    T.eq(note(ns), "Searching...")
    T.eq(#held, 1, "one wait")
    held[1]()
    frame(3)
    T.falsy(ns.Browse.searching, "given up")
    T.eq(note(ns), "The search failed. Try Refresh.")
end)

-- Marks and settings

T.test("lfg: a friend or guild member's row carries its icon and the hover names it", function()
    local ns = load()
    local kinds = { ["Gorrak Stonefist"] = "guild", ["Sela"] = "friend" }
    ns.Order.Kind = function(name) return kinds[name] end
    open(ns)
    tab(ns, "find")
    local guild, friend, other = rowOf(ns, 17), rowOf(ns, 19), rowOf(ns, 18)
    T.truthy(guild.mark:IsShown(), "a guild member's mark")
    T.truthy(ends(guild.mark.icon:GetTexture(), "ui-guild.png"))
    T.truthy(ends(friend.mark.icon:GetTexture(), "ui-friend.png"), "a friend's")
    T.eq(guild.mark:GetWidth(), ns.Rows.MARK)
    T.rgb(tint(guild.mark.icon), DaylightUI.Style.INK.LABEL)
    local left = 8
    T.eq(select(4, guild.mark:GetPoint(1)), left, "the mark at the left")
    T.eq(select(4, guild.name:GetPoint(1)), left + ns.Rows.MARK + ns.Rows.MARK_GAP, "the name after it")
    T.falsy(other.mark:IsShown(), "no slot for the rest")
    T.eq(select(4, other.name:GetPoint(1)), left, "their name starts at the left")
    local tip = recordTips()
    guild.mark:GetScript("OnEnter")(guild.mark)
    T.truthy(bare(table.concat(tip.lines, "\n")):find(ns.Order.Word("guild"), 1, true), "the hover names it: " .. table.concat(tip.lines, "\n"))
    frame(3)
    T.truthy(guild.hi:IsShown(), "the row stays lit under it")
    guild.mark:GetScript("OnLeave")(guild.mark)
    -- Marks off: no icon.
    DaylightUI:Set("GroupFinder", "marks", false)
    frame(5)
    T.falsy(rowOf(ns, 17).mark:IsShown(), "marks off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: notes off hides the note line and every row is 46", function()
    local ns = find()
    T.eq(rowOf(ns, 17):GetHeight(), ns.Rows.GROUP_NOTE, "on: the note's row is taller")
    DaylightUI:Set("GroupFinder", "showNotes", false)
    frame(5)
    for _, b in ipairs(rows(ns)) do
        T.eq(b:GetHeight(), 46, bare(b.name:GetText()))
        T.falsy(b.note:IsShown() or b.noteIcon:IsShown(), "no note line")
    end
    T.eq(ns.Rows.PERSON, 46, "the Who list's rows line up with them")
    local tip = recordTips()
    local row = rowOf(ns, 17)
    row:GetScript("OnEnter")(row)
    T.truthy(table.concat(tip.lines, "\n"):find("need dps", 1, true), "the note is still in the tooltip")
end)

T.test("lfg: the options page edits both messages and lists the tokens", function()
    local ns = load()
    local item
    for _, g in ipairs(ns.OPTIONS.pages[1].groups) do
        for _, it in ipairs(g.items) do if it.type == "custom" and it.label == "Ask to Join and Invite messages" then item = it end end
    end
    T.truthy(item, "the messages row")
    for _, w in ipairs({ "whisper", "message", "ask to join", "invite" }) do
        T.truthy(item.search:find(w, 1, true), "searched by " .. w)
    end
    local row = CreateFrame("Frame", nil, UIParent)
    row:SetSize(500, 200)
    item.build(row)
    item.update(row)
    local Say = ns.Say
    T.eq(row.ask.input:GetText(), "", "the default shows as the hint")
    T.eq(row.ask.input.hint:GetText(), Say.ASK_DEFAULT)
    T.eq(row.invite.input.hint:GetText(), Say.INVITE_DEFAULT)
    T.truthy(item.height(row) > 0)
    -- Typing and leaving the box saves it.
    row.ask.input:SetText("Hi, %class% %level% for %dungeon%?")
    row.ask.input:GetScript("OnEditFocusLost")(row.ask.input)
    T.eq(Say.AskMessage(), "Hi, %class% %level% for %dungeon%?", "Ask to Join's, your character's own")
    row.invite.input:SetText("Come along to %dungeon_en%!")
    row.invite.input:GetScript("OnEditFocusLost")(row.invite.input)
    T.eq(DaylightUI:Get("GroupFinder", "inviteMessage"), "Come along to %dungeon_en%!", "the invite message")
    -- Emptied: back to the default.
    row.invite.input:SetText("")
    row.invite.input:GetScript("OnEditFocusLost")(row.invite.input)
    T.eq(DaylightUI:Get("GroupFinder", "inviteMessage"), "")
    -- Shown again from what is saved.
    Say.SetAskMessage("Hello there")
    item.update(row)
    T.eq(row.ask.input:GetText(), "Hello there")
    local tokens = row.tokens:GetText()
    for _, t in ipairs({ "%class%", "%level%", "%talents%", "%role%", "%dungeon%", "%dungeon_en%" }) do
        T.truthy(tokens:find(t, 1, true), t .. " listed: " .. tokens)
    end
    -- The other new settings have rows and descriptions.
    local keys = {}
    for _, g in ipairs(ns.OPTIONS.pages[1].groups) do
        for _, it in ipairs(g.items) do if it.key then keys[it.key] = it end end
    end
    for _, k in ipairs({ "showNotes", "marks", "soloSort" }) do
        T.truthy(keys[k] and type(keys[k].desc) == "string", k)
    end
    local values, order = keys.soloSort.choices()
    T.eq(#order, 6, "six ways to sort solo players")
    for _, k in ipairs(order) do T.truthy(values[k], k) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The shared rest and the guild roster

T.test("lfg: Unlist on List yourself shares the 2 s rest", function()
    local ns = load()
    listed(1)
    open(ns)
    tab(ns, "list")
    local foot = ns.Listing.page.foot.buttons[2]
    T.eq(foot.text:GetText(), "Unlist")
    T.truthy(ns.Say.Rested(), "an Ask to Join just went out")
    foot:GetScript("OnClick")(foot)
    frame(5)
    T.eq(#LW.Calls("RemoveListing"), 0, "Unlist waits out the rest")
    stub.Advance(ns.Say.REST + 0.1)
    foot = ns.Listing.page.foot.buttons[2]
    foot:GetScript("OnClick")(foot)
    frame(5)
    T.eq(#LW.Calls("RemoveListing"), 1, "then it unlists")
    T.falsy(ns.Say.Rested(), "and starts the rest itself")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: opening the window asks for the guild roster once", function()
    local ns = load()
    local woke = 0
    ns.Order.Wake = function() woke = woke + 1 end
    open(ns)
    T.eq(woke, 1, "once on opening")
    tab(ns, "find")
    tab(ns, "who")
    T.eq(woke, 1, "not on a tab")
    ns.Window.Close()
    frame(20)
    open(ns)
    T.eq(woke, 2, "again on the next opening")
end)
