-- Listing a group of your own on retail: what is picked, what the form asks for, why it
-- can't be listed yet, and the calls that list it. The rules are the game's own
-- (LFGList.lua, LFGListEntryCreation_*). Nothing here draws.
--
-- The name and the details never pass through here: the client reads them out of its own
-- two boxes, and only it may write in them.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Retail = ns.Retail
local Data, Groups, Search = Retail.Data, Retail.Groups, Retail.Search
local ask, plain = ns.Data.Ask, ns.Data.Plain

-- view: the category (Groups.Views) · act, group: the activity and its dungeon or raid ·
-- style · voice: on or not, kind: which · private · same: your faction only · need: the
-- numbers typed · edit: the listing being changed · auto: a quest's or scenario's group
local Post = { need = {}, SHORT = 5, LONG = 17, SCENARIO = GROUP_FINDER_ACTIVITY_CUSTOM_PVE or 16 }
Retail.Post = Post

local HOME = LE_PARTY_CATEGORY_HOME or 1
local F = Enum.LFGListFilter

local function global(name, ...)
    local fn = _G[name]
    if type(fn) == "function" then return fn(...) end
end
-- A call that changes something: an error in it is reported.
local function tell(name, ...)
    local ok, v = DUI.SafeReturn(C_LFGList[name], ...)
    return ok and v or nil
end
local function gameWords(key, fallback) return _G[key] or fallback end

function Post.Info() return Groups.Activity(Post.act) end
function Post.Category()
    local c = Post.view and ask("GetLfgCategoryInfo", Post.view.category)
    return type(c) == "table" and c or {}
end

-- What can be listed -----------------------------------------------------------------

-- Every category, in the rail's order. Custom is on both sides of the game's window.
function Post.Views()
    local out, seen = {}, {}
    local function add(v) if not seen[v.key] then seen[v.key] = true; out[#out + 1] = v end end
    for _, c in ipairs(Data.Categories("PvE")) do
        for _, v in ipairs(Groups.Views(c.id)) do add(v) end
    end
    if not Data.Remix() then
        for _, v in ipairs(Groups.Views("pvp")) do
            if v.category == Data.CUSTOM then v.name = string.format(L["%s: PvP"], v.name) end
            add(v)
        end
    end
    return out
end

-- Dungeons only list recommended ones, but the form asks for all and shortens by itself.
local function picked(view) return view.category == Data.DUNGEONS and 0 or view.filters end
local function filters() return bit.bor(Groups.Base(Post.view), picked(Post.view)) end

-- The activity a first look lands on: where you are, then the highest level, then the
-- item level you reach, then one your group still fits in.
local function best(category, group, filter)
    local size, mine = math.max(global("GetNumGroupMembers", HOME) or 0, 1), plain((GetAverageItemLevel())) or 0
    local top
    for _, id in ipairs(ask("GetAvailableActivities", category, group, filter) or {}) do
        local info = Groups.Activity(id)
        if info then
            local one = { id = id, here = plain(ask("GetActivityInfoExpensive", id)) == true, level = info.minLevel or 0, ilvl = info.ilvlSuggestion or 0,
                fits = size < (info.maxNumPlayers or 0) }
            local better
            if not top then better = true
            elseif one.here ~= top.here then better = one.here
            elseif one.level ~= top.level then better = one.level > top.level
            elseif one.ilvl ~= top.ilvl then
                better = one.ilvl > top.ilvl and one.ilvl <= mine or one.ilvl <= mine and top.ilvl > mine or one.ilvl < top.ilvl and one.ilvl > mine
            else better = one.fits and not top.fits end
            if better then top = one end
        end
    end
    return top and top.id
end

-- The name the game makes for the group: always for a Mythic+ one, and wherever you may
-- not type your own. Only from a click; opened any other way it waits for the next one.
local function autoName() return Post.act and Post.group and (Post.Info().isMythicPlusActivity or Post.Locked()) end
function Post.Title(clicked)
    if not autoName() then Post.owed = nil return end
    if not clicked then Post.owed = true return end
    Post.owed = nil
    tell("SetEntryTitle", Post.act, Post.group, nil, Post.style or 0)
end

-- An activity picked. Your faction's tick starts over each time, as in the game's form.
function Post.Select(act, clicked)
    local info = Groups.Activity(act)
    if not info then Post.act, Post.group = nil, nil return end
    Post.act, Post.group, Post.failed = act, info.groupFinderActivityGroupID, nil
    Post.same = Post.Faction() == "forced"
    Post.Title(clicked)
end
function Post.SelectGroup(group, clicked) Post.Select(best(Post.view.category, group, filters()), clicked) end

-- Everything but the category empty again.
function Post.Clear()
    ask("ClearCreationTextFields")
    Post.need, Post.private, Post.same, Post.failed = {}, false, false, nil
    local saved = ns.Setting and ns.Setting("playstyle")
    Post.style = ns.Data.PlaystyleWord(saved) and saved or nil
    Post.SetVoice(type(LFGVoiceChatUtil) == "table" and LFGVoiceChatUtil.GetDefaultVoiceMode() or 0)
end

function Post.SetView(view, clicked)
    Post.view = view
    Post.Clear()
    Post.Select(best(view.category, nil, filters()), clicked)
end

-- The form opens: what was picked and typed for this category stays. Started from a page
-- of groups (view), your key's dungeon is picked again.
function Post.Open(view, clicked)
    local views = Post.Views()
    local want = view and view.key or Post.view and Post.view.key or Retail.Find.views[Data.DUNGEONS]
    local to = views[1]
    for _, v in ipairs(views) do
        if v.key == want then to = v break end
        if v.category == Data.DUNGEONS then to = v end
    end
    if not to then Post.view, Post.act = nil, nil return end
    local keep = Post.view and Post.view.key == to.key and Post.act and ask("GetLfgCategoryInfo", to.category)
    if not keep or view and keep.preferCurrentArea then Post.SetView(to, clicked) else Post.view = to end
    if to.category == Data.DUNGEONS and Post.act and (view or not keep) then
        local act = ask("GetOwnedKeystoneActivityAndGroupAndLevel") or ask("GetOwnedKeystoneActivityAndGroupAndLevel", true)
        if act then Post.Select(act, clicked) end
    end
end

-- The dungeon or raid menu: { { group = id } or { act = id }, ... } with their names, and
-- whether the picker holds more. With many, only the recommended ones.
function Post.Things()
    local function read(filter)
        local out = {}
        for _, id in ipairs(ask("GetAvailableActivityGroups", Post.view.category, filter) or {}) do
            local name, order = C_LFGList.GetActivityGroupInfo(id)
            if name then out[#out + 1] = { group = id, name = name, order = order or 0 } end
        end
        for _, id in ipairs(ask("GetAvailableActivities", Post.view.category, 0, filter) or {}) do
            local info = Groups.Activity(id)
            if info then out[#out + 1] = { act = id, name = info.shortName or info.fullName, order = info.orderIndex or 0 } end
        end
        return out
    end
    local all, more = read(filters()), false
    local out = all
    if picked(Post.view) == 0 and #all > Post.SHORT then
        local few = read(bit.bor(filters(), F.Recommended))
        if #few > 0 then
            -- Your favorites are never left to the picker.
            local fav, there = ns.Filters.Favorites(), {}
            for _, t in ipairs(few) do if t.group then there[t.group] = true end end
            for _, t in ipairs(all) do if t.group and fav[t.group] and not there[t.group] then few[#few + 1] = t end end
            out, more = few, #few < #all
        end
    end
    -- table.sort may swap equals, so the order they came in decides those.
    for i, t in ipairs(out) do t.i = i end
    table.sort(out, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.i < b.i end)
    return Retail.Filter.Favored(out, "group"), more or #out > Post.LONG
end

-- The difficulties of the picked one, shortened the same way.
function Post.Levels()
    local all = ask("GetAvailableActivities", Post.view.category, Post.group, filters()) or {}
    if picked(Post.view) ~= 0 or #all <= Post.SHORT then return all, false end
    local few = ask("GetAvailableActivities", Post.view.category, Post.group, bit.bor(filters(), F.Recommended)) or {}
    if #few > 0 then return few, #few ~= #all end
    return { unpack(all, 1, Post.SHORT) }, true
end

-- The picker's list for what is typed. group: only that dungeon's or raid's.
function Post.Search(group, text)
    local filter = filters()
    if Post.view.category == Data.DUNGEONS then filter = bit.bor(filter, F.Recommended) end
    return Search.List(Post.view.category, group, filter, text)
end

-- The fields ----------------------------------------------------------------------------

-- "off": the tick isn't there · "forced": your faction only, whatever you want · "free"
function Post.Faction()
    if not Post.Category().allowCrossFaction then return "off" end
    return Post.Info() and Post.Info().allowCrossFaction and "free" or "forced"
end

-- The rows in "Who can sign up" for the picked activity, in the form's order.
function Post.Fields()
    local info, out = Post.Info(), {}
    if not info then return out end
    out[1] = info.isPvpActivity and "pvpItem" or "item"
    if info.isMythicPlusActivity then out[#out + 1] = "key" end
    if info.isRatedPvpActivity then out[#out + 1] = "pvp" end
    out[#out + 1] = "voice"
    out[#out + 1] = "private"
    if Post.Faction() ~= "off" then out[#out + 1] = "same" end
    return out
end

local TOO_HIGH = {
    item = function(n) return n > (plain((GetAverageItemLevel())) or n) and gameWords("LFG_LIST_ILVL_ABOVE_YOURS", L["That is above your own item level."]) end,
    pvpItem = function(n) return n > (plain((select(3, GetAverageItemLevel()))) or n) and gameWords("LFG_LIST_PVP_ILVL_ABOVE_YOURS", L["That is above your own PvP item level."]) end,
    key = function(n) return ask("ValidateRequiredDungeonScore", n) == false and gameWords("LFG_LIST_DUNGEON_SCORE_ABOVE_YOURS", L["That is above your own rating."]) end,
    pvp = function(n) return ask("ValidateRequiredPvpRatingForActivity", Post.act, n) == false and gameWords("LFG_LIST_PVP_RATING_ABOVE_YOURS", L["That is above your own rating."]) end,
}
-- Why a number typed is refused, or nil.
function Post.Refused(key)
    local n = tonumber(Post.need[key] or "")
    return n and TOO_HIGH[key](n) or nil
end

-- Mode 0 is none; the kind is remembered for the next tick.
function Post.SetVoice(mode)
    local V = Enum.LFGEntryVoiceMode or { Legacy = 1, Discord = 2 }
    Post.voice = (mode or 0) ~= 0
    Post.kind = Post.voice and mode or Post.Discord() and V.Discord or V.Legacy
end
function Post.Discord() return Groups.Yes("C_Discord", "IsVoiceEnabled") end
function Post.VoiceKinds()
    local V = Enum.LFGEntryVoiceMode or { Legacy = 1, Discord = 2, Custom = 3 }
    if Post.Discord() then return { V.Discord, V.Legacy, V.Custom } end
    return { V.Legacy, V.Custom }
end

-- A name still the automatic one follows the new playstyle.
function Post.PickStyle(style)
    local was = Post.style or 0
    Post.style, Post.failed = style, nil
    DUI:Set("GroupFinder", "playstyle", style)
    if Post.act and Post.group and (Post.owed or ask("DoesEntryTitleMatchPrebuiltTitle", Post.act, Post.group, nil, was) == true) then Post.Title(true) end
end

-- Locks ------------------------------------------------------------------------------------

-- An account without an authenticator, or a character below the top level, can't type:
-- { auth, level } of what is missing, or nil.
function Post.Locked()
    local auth = ask("IsPlayerAuthenticatedForLFG", Post.view and Post.view.category) ~= false
    local level = not (Post.act and ask("ListingUsesEndgameEditRestrictions", Post.act) and ask("IsPlayerValidForEndgameFieldEdits") == false)
    if auth and level then return nil end
    return { auth = not auth, level = not level }
end
-- short: the words in the box, else the tooltip's.
function Post.LockWords(lock, short)
    local which = lock.auth and lock.level and "AUTHENTICATOR_AND_MAXLEVEL" or lock.level and "MAXLEVEL" or "AUTHENTICATOR"
    return _G["LFG_" .. which .. (short and "_DESCRIPTION_BOX" or "_BUTTON_TOOLTIP")]
        or (lock.auth and L["Needs an authenticator on your account."] or L["Needs a character of the highest level."])
end
-- A key group without an authenticator needs that dungeon's keystone.
function Post.KeyLocked()
    local info = Post.Info()
    return info ~= nil and info.isMythicPlusActivity == true and ask("IsPlayerAuthenticatedForLFG", info.categoryID) == false
        and not ask("GetKeystoneForActivity", Post.act)
end

-- The two boxes' text, or nil where it can't be read.
function Post.Name()
    local f = Post.Creation()
    return f and plain(f.Name:GetText())
end
function Post.Details()
    local d = _G.LFGListCreationDescription
    return type(d) == "table" and d.EditBox and plain(d.EditBox:GetText()) or nil
end
function Post.Creation()
    local list = _G.LFGListFrame
    local f = type(list) == "table" and list.EntryCreation
    return type(f) == "table" and type(f.Name) == "table" and f or nil
end

function Post.Hidden() return ask("IsCensoredActiveEntryUnresolved") == true end

-- What holds the button back, in the game's order, or nil. The second answer: it takes an
-- authenticator.
function Post.Why()
    if not Post.edit then
        if not Groups.Leads() then return gameWords("LFG_LIST_NOT_LEADER", L["Only the leader can start a group."]) end
        local quiet = Groups.WhyFind()
        if quiet then return quiet end
        if global("IsRestrictedAccount") == true then return gameWords("ERR_RESTRICTED_ACCOUNT_LFG_LIST_TRIAL", L["Not on a trial account."]) end
    end
    local info = Post.Info()
    if not info then return Groups.Nothing() end
    local most = info.maxNumPlayers or 0
    if most > 0 and (global("GetNumGroupMembers", HOME) or 0) >= most then return string.format(gameWords("LFG_LIST_TOO_MANY_FOR_ACTIVITY", L["It takes fewer than %d players."]), most) end
    if not Post.style then return gameWords("GROUP_FINDER_PLAYSTYLE_REQUIRED", L["Pick how you play."]) end
    if Post.KeyLocked() then return gameWords("LFG_AUTHENTICATOR_BUTTON_MYTHIC_PLUS_TOOLTIP", L["Needs an authenticator, or this dungeon's keystone."]), true end
    local name = Post.Name()
    if name and not string.find(name, "%S") and not Post.owed then return gameWords("LFG_LIST_MUST_HAVE_NAME", L["Give your group a name."]) end
    for _, key in ipairs({ "item", "pvpItem", "key", "pvp" }) do
        for _, shown in ipairs(Post.Fields()) do
            local why = shown == key and Post.Refused(key)
            if why then return why end
        end
    end
    local details = Post.Details()
    if Post.Hidden() and name and details and ask("DoesCensoredTextMatch", name, details) == true then
        return gameWords("CENSORED_LFG_EDIT_UNCHANGED", L["Change the words that were hidden first."])
    end
    return Groups.Busy(false)
end

-- Listing ----------------------------------------------------------------------------------

local function send(what, spec)
    -- The answer can come while the call still runs, so what is waited for is set first.
    Post.waiting, Post.failed = what == "CreateListing" or nil, nil
    local ok = tell(what, spec) == true
    if ok and type(LFGVoiceChatUtil) == "table" and LFGVoiceChatUtil.UpdateLeaderVoiceProvider then
        DUI.SafeCall(LFGVoiceChatUtil.UpdateLeaderVoiceProvider, spec.voiceMode)
    end
    if not ok then Post.Failed() end
    return ok
end

local function number(key)
    for _, shown in ipairs(Post.Fields()) do if shown == key then return tonumber(Post.need[key] or "") or 0 end end
    return 0
end

-- List group, or Done. From a click only.
function Post.Send()
    if Post.waiting or Post.Why() then return false end
    if Post.owed then Post.Title(true) end
    local was = Post.edit
    local spec = { activityIDs = { Post.act }, questID = was and was.questID or 0, isAutoAccept = was ~= nil and was.autoAccept == true,
        isCrossFactionListing = Post.Faction() ~= "off" and not Post.same, isPrivateGroup = Post.private == true, playstyle = 0,
        generalPlaystyle = Post.style, requiredDungeonScore = number("key"), requiredPvpRating = number("pvp"),
        requiredItemLevel = math.max(number("item"), number("pvpItem")), voiceMode = Post.voice and Post.kind or 0 }
    if not was then return send("CreateListing", spec) end
    Post.edit = nil
    if was.cross == spec.isCrossFactionListing then
        spec.questID = was.questID
        return send("UpdateListing", spec)
    end
    -- The server keeps the two kinds of group apart, so this one is listed anew.
    Post.relisting = true
    tell("RemoveListing")
    return send("CreateListing", spec)
end

-- A group for a quest or a scenario needs no form. From a click only.
function Post.SendAuto()
    local a = Post.auto
    Post.auto = nil
    if not a or Post.waiting then return false end
    ask("ClearCreationTextFields")
    if a.kind == "scenario" then
        Post.waiting, Post.failed = true, nil
        local ok = tell("CreateScenarioListing", a.act, 0, true, false, a.id) == true
        if not ok then Post.Failed() end
        return ok
    end
    Post.SetVoice(type(LFGVoiceChatUtil) == "table" and LFGVoiceChatUtil.GetDefaultVoiceMode() or 0)
    return send("CreateListing", { activityIDs = { a.act }, questID = a.id, isAutoAccept = true, isPrivateGroup = false, playstyle = 0,
        requiredItemLevel = 0, voiceMode = Post.voice and Post.kind or 0 })
end
-- It holds until you look for something else.
function Post.SetAuto(kind, id)
    local act = kind == "scenario" and Post.SCENARIO or ask("GetActivityIDForQuestID", id)
    Post.auto = act and id and { kind = kind, act = act, id = id, text = Search.Text() } or nil
end

-- From a click only.
function Post.Remove() tell("RemoveListing") end

-- Editing ----------------------------------------------------------------------------------

-- In a boss fight your own listing can't be read.
local function hidden()
    local e = ask("GetActiveEntryInfo")
    if type(e) ~= "table" or DUI.IsSecret(e) or plain(e.activityIDs) == nil then return L["The game hides your group's details right now. Try again after the fight."] end
end
Post.HiddenNow = hidden

function Post.WhyEdit()
    if not Groups.Leads() then return gameWords("LFG_LIST_NOT_LEADER", L["Only the leader can do that."]) end
    if global("IsRestrictedAccount") == true then return gameWords("ERR_RESTRICTED_ACCOUNT_LFG_LIST_TRIAL", L["Not on a trial account."]) end
    return hidden()
end

-- The search an activity belongs to: its category, on its own side.
function Post.ViewOf(info)
    local side = bit.band(info.filters or 0, F.PvP) ~= 0 and "PvP" or "PvE"
    local view
    for _, v in ipairs(Post.Views()) do
        local fits = v.category == info.categoryID and v.side == side
        if fits and (view == nil or v.filters ~= 0 and bit.band(info.filters or 0, v.filters) ~= 0) then view = v end
    end
    return view
end

function Post.Edit()
    if Post.WhyEdit() then return false end
    local e = ask("GetActiveEntryInfo")
    local act = plain(e.activityIDs[1])
    local info = Groups.Activity(act)
    if not info then return false end
    Post.view = Post.ViewOf(info)
    if not Post.view then return false end
    Post.act, Post.group, Post.owed, Post.failed = act, info.groupFinderActivityGroupID, nil, nil
    local function text(v) v = plain(v); return type(v) == "number" and v > 0 and tostring(math.floor(v)) or "" end
    Post.need = { [info.isPvpActivity and "pvpItem" or "item"] = text(e.requiredItemLevel), key = text(e.requiredDungeonScore), pvp = text(e.requiredPvpRating) }
    Post.SetVoice(plain(e.voiceMode))
    local cross = plain(e.isCrossFactionListing) == true
    local style = plain(e.generalPlaystyle)
    Post.private, Post.same, Post.style = plain(e.privateGroup) == true, not cross, ns.Data.PlaystyleWord(style) and style or nil
    Post.edit = { questID = plain(e.questID), autoAccept = plain(e.autoAccept) == true, cross = cross }
    ask("CopyActiveEntryInfoToCreationFields")
    return true
end

-- Everyone who signs up is invited, or not. The rest of the listing goes back as it was,
-- its words by way of the game's two boxes. From a click only.
function Post.SetAutoAccept(on)
    if not Groups.Leads() or hidden() then return false end
    local e = ask("GetActiveEntryInfo")
    ask("CopyActiveEntryInfoToCreationFields")
    return tell("UpdateListing", { activityIDs = e.activityIDs, questID = plain(e.questID) or 0, isAutoAccept = on == true,
        isCrossFactionListing = plain(e.isCrossFactionListing) == true, isPrivateGroup = plain(e.privateGroup) == true, playstyle = plain(e.playstyle) or 0,
        generalPlaystyle = plain(e.generalPlaystyle), requiredDungeonScore = plain(e.requiredDungeonScore) or 0, requiredPvpRating = plain(e.requiredPvpRating) or 0,
        requiredItemLevel = plain(e.requiredItemLevel) or 0, voiceMode = plain(e.voiceMode) or 0 }) == true
end

-- The words a quest's group shows while it has none of its own.
function Post.QuestWords()
    local q = Post.edit and Post.edit.questID
    if not q or q == 0 or type(LFGListUtil_GetQuestDescription) ~= "function" then return nil end
    local ok, text = DUI.SafeReturn(LFGListUtil_GetQuestDescription, q)
    return ok and plain(text) or nil
end

-- What the server says about the listing.
function Post.Entry()
    if Data.Listed() then
        Post.waiting, Post.failed, Post.relisting = nil, nil, nil
    elseif not Post.relisting then
        Post.edit = nil
    end
end
function Post.Failed()
    Post.waiting, Post.relisting, Post.failed = nil, nil, true
end

function Post.Leaver()
    local info = Post.Info()
    return info ~= nil and info.isMythicPlusActivity == true and Groups.Yes("C_InstanceLeaver", "IsPlayerLeaver")
end

-- Who is in your group and which roles it still wants, as the places on a group's row
-- take them, and how many you are. The game gives no classes for your own group, so
-- those come from its members; one without a role counts as damage, as in the game.
function Post.Counts(info)
    info = info or Post.Info()
    local c = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0, classesByRole = {} }
    local function add(role, class)
        if c[role] == nil or role == "NOROLE" then role = "DAMAGER" end
        c[role] = c[role] + 1
        if class then
            local by = c.classesByRole[role] or {}
            c.classesByRole[role] = by
            by[class] = (by[class] or 0) + 1
        end
    end
    add(Groups.MyRole() or "DAMAGER", plain((select(2, UnitClass("player")))))
    local n = Data.Grouped() and global("GetNumGroupMembers", HOME) or 1
    local raid = global("IsInRaid", HOME) == true
    for i = 1, raid and n or n - 1 do
        local unit = (raid and "raid" or "party") .. i
        if not raid or plain(UnitIsUnit(unit, "player")) ~= true then add(plain(UnitGroupRolesAssigned(unit)) or "DAMAGER", plain((select(2, UnitClass(unit))))) end
    end
    if info and info.maxNumPlayers == 5 then
        for role, want in pairs(ns.Data.FIVE_SHAPE) do c[role .. "_REMAINING"] = math.max(0, want - c[role]) end
    end
    return c, math.max(n, 1)
end
