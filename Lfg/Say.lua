-- Messages the group finder sends for the player: Ask to Join and Invite.
-- Every whisper goes through Say.Send, which sends only what the client takes: not in
-- chat lockdown, a readable name, at most 255 bytes. Anything else opens an empty
-- whisper to that player instead, so the player can still write by hand.
-- The 2 s rest and the asked marks are times and flags read on click: nothing ticks.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L

local Say = {}
ns.Say = Say

Say.REST = 2      -- seconds between Ask to Join, Invite and Unlist, shared
Say.MAX = 255     -- bytes the client takes in one chat message
-- Sent to other players, so never translated.
Say.ASK_DEFAULT = "Hi! I am a %talents% %class%, %level%. Inv please to %dungeon_en%"
Say.INVITE_DEFAULT = "Hey! Want to join %dungeon_en%?"

local secret = DUI.IsSecret

-- A name a whisper can go to: a plain, non-empty string.
local function usable(name)
    if type(name) ~= "string" or secret(name) then return nil end
    if name == "" then return nil end
    return name
end

local function locked()
    local C = C_ChatInfo
    return type(C) == "table" and type(C.InChatMessagingLockdown) == "function" and C.InChatMessagingLockdown() == true
end

-- Would Say.Send send this?
function Say.CanSend(name, text)
    if locked() or not usable(name) then return false end
    return type(text) == "string" and not secret(text) and text ~= "" and #text <= Say.MAX
end

-- Whispers text to name. True when sent; otherwise nothing goes out and an empty
-- whisper to that player opens when the name can be read.
function Say.Send(name, text)
    if not Say.CanSend(name, text) then
        name = usable(name)
        if name then ns.Data.Whisper(name) end
        return false
    end
    return DUI.SafeCall(C_ChatInfo.SendChatMessage, text, "WHISPER", nil, name) == true
end

-- The shared rest

local restAt

function Say.Rest()
    if not restAt then return 0 end
    return math.max(0, Say.REST - (GetTime() - restAt))
end

-- Starts the rest. False, doing nothing, while still resting. "LfgRest" fires as it
-- starts and once as it ends (one timer), so the buttons that share it dim meanwhile.
local function restEnds(at)
    C_Timer.After(math.max(0, Say.REST - (GetTime() - at)), function()
        if restAt ~= at then return end
        if Say.Rest() > 0 then return restEnds(at) end
        DUI.Fire("LfgRest", false)
    end)
end

function Say.Rested()
    if Say.Rest() > 0 then return false end
    restAt = GetTime()
    DUI.Fire("LfgRest", true)
    restEnds(restAt)
    return true
end

-- Listings asked this session, by id. A reload forgets them, as the listings change.
local asked = {}

function Say.Asked(id)
    return id ~= nil and asked[id] == true
end

-- The messages

function Say.AskMessage()
    local char = DUI.DB.Character()
    local lfg = type(char) == "table" and char.lfg
    local text = type(lfg) == "table" and lfg.askMessage
    return (type(text) == "string" and text ~= "") and text or Say.ASK_DEFAULT
end

-- An empty text goes back to the default.
function Say.SetAskMessage(text)
    local char = DUI.DB.Character()
    if type(char) ~= "table" then return end
    text = type(text) == "string" and string.match(text, "^%s*(.-)%s*$") or ""
    if text == "" or text == Say.ASK_DEFAULT then
        if type(char.lfg) == "table" then char.lfg.askMessage = nil end
        return
    end
    if type(char.lfg) ~= "table" then char.lfg = {} end
    char.lfg.askMessage = text
end

function Say.InviteMessage()
    local text = ns.Setting and ns.Setting("inviteMessage")
    return (type(text) == "string" and text ~= "") and text or Say.INVITE_DEFAULT
end

-- What the tokens say

-- Class and tree words stay English, like the default messages they fill.
local CLASS_WORD = { WARRIOR = "warrior", PALADIN = "paladin", HUNTER = "hunter", ROGUE = "rogue", PRIEST = "priest",
    SHAMAN = "shaman", MAGE = "mage", WARLOCK = "warlock", DRUID = "druid",
    DEATHKNIGHT = "death knight", MONK = "monk", DEMONHUNTER = "demon hunter", EVOKER = "evoker" }
local TREE_WORD = {
    WARRIOR = { "arms", "fury", "protection" },
    PALADIN = { "holy", "protection", "retribution" },
    HUNTER = { "beast mastery", "marksmanship", "survival" },
    ROGUE = { "assassination", "combat", "subtlety" },
    PRIEST = { "discipline", "holy", "shadow" },
    SHAMAN = { "elemental", "enhancement", "restoration" },
    MAGE = { "arcane", "fire", "frost" },
    WARLOCK = { "affliction", "demonology", "destruction" },
    DRUID = { "balance", "feral", "restoration" },
}
local ENGLISH = { enUS = true, enGB = true }

local function classToken()
    local _, token = UnitClass("player")
    token = ns.Data.Plain(token)
    return type(token) == "string" and token or nil
end

local function classWord()
    local token = classToken()
    return token and (CLASS_WORD[token] or string.lower(token)) or ""
end

local function levelWord()
    local level = UnitLevel and ns.Data.Plain(UnitLevel("player"))
    return type(level) == "number" and level > 0 and tostring(level) or ""
end

-- The tree with the most points (the leftmost on a tie), from the talents page's own
-- reading. An English client says the game's own tree name; another language the
-- English word for that tree's place. "" with no points or no trees.
local talentsAt, talentsWord
local function talentWord()
    local now = GetTime()
    if talentsAt and now - talentsAt < 1 then return talentsWord end   -- a tooltip may redraw often
    talentsAt, talentsWord = now, ""
    if DUI.IS_RETAIL then
        -- Your specialization, in the game's own words.
        local S = C_SpecializationInfo
        local at = type(S) == "table" and ns.Data.Plain(S.GetSpecialization())
        local _, name = nil, nil
        if type(at) == "number" then _, name = S.GetSpecializationInfo(at) end
        name = ns.Data.Plain(name)
        talentsWord = type(name) == "string" and string.lower(name) or ""
        return talentsWord
    end
    local TD = DUI.Book and DUI.Book.TalentData
    if not (TD and TD.Read) then return "" end
    local ok, data = DUI.SafeReturn(TD.Read)
    if not (ok and type(data) == "table" and type(data.trees) == "table") then return "" end
    local best, at
    for i, t in ipairs(data.trees) do
        if type(t.spent) == "number" and t.spent > 0 and (not best or t.spent > best.spent) then best, at = t, i end
    end
    if not best then return "" end
    local locale = type(GetLocale) == "function" and GetLocale() or ""
    local word
    if ENGLISH[locale] and type(best.name) == "string" and best.name ~= "" then
        word = string.lower(best.name)
    else
        local words = TREE_WORD[classToken() or ""]
        word = words and words[at]
    end
    talentsWord = word or ""
    return talentsWord
end

local ROLE_WORD = { { "tank", "tank" }, { "healer", "healer" }, { "dps", "dps" } }
local function roleWord()
    local picked = ns.Data.Roles()
    if DUI.IS_RETAIL then
        local _, tank, healer, dps = GetLFGRoles()
        picked = { tank = tank, healer = healer, dps = dps }
    end
    local words = {}
    for _, w in ipairs(ROLE_WORD) do
        if picked[w[1]] then words[#words + 1] = w[2] end
    end
    if #words <= 1 then return words[1] or "" end
    return table.concat(words, ", ", 1, #words - 1) .. " or " .. words[#words]
end

local function dungeonWords(r)
    local id = type(r) == "table" and type(r.acts) == "table" and r.acts[1] or nil
    if type(id) ~= "number" then return "", "" end
    local here = ns.Data.ActivityName(id) or ""
    return here, ns.Names.English(id) or here
end

-- Fills the tokens. A token with nothing to say goes with the space and comma
-- around it. Other % signs stay as typed.
local GONE = "\1"
function Say.Fill(text, r)
    if type(text) ~= "string" then return "" end
    local here, english = dungeonWords(r)
    local words = {
        class = classWord, level = levelWord, talents = talentWord, role = roleWord,
        dungeon = function() return here end, dungeon_en = function() return english end,
    }
    local out = string.gsub(text, "%%([%a_]+)%%", function(key)
        local fn = words[string.lower(key)]
        if not fn then return nil end
        local v = fn()
        if type(v) ~= "string" or v == "" then return GONE end
        return v
    end)
    if not string.find(out, GONE, 1, true) then return out end
    out = string.gsub(out, "\1[%s\1]*\1", GONE)               -- empties side by side are one
    out = string.gsub(out, "\1%s*,", GONE)                    -- "a %talents%, 60": its comma goes too
    out = string.gsub(out, ",%s*\1(%s*[%.!?;:])", GONE .. "%1") -- "shaman, %level%.": the comma before it
    out = string.gsub(out, "\1[%s\1]*\1", GONE)               -- and again, once their commas went
    out = string.gsub(out, ",%s*\1%s*$", "")
    out = string.gsub(out, "%s*\1%s*([%.!?;:,])", "%1")       -- right before punctuation
    out = string.gsub(out, "^%s*\1%s*", "")
    out = string.gsub(out, "%s*\1%s*$", "")
    out = string.gsub(out, "(%S)%s*\1%s*(%S)", "%1 %2")       -- between words: one space
    out = string.gsub(out, GONE, "")
    return out
end

-- Splits text at spaces into parts of at most Say.MAX bytes. A word longer than
-- that is cut between characters, never inside one.
function Say.Split(text)
    local parts, cur = {}, ""
    local function push() if cur ~= "" then parts[#parts + 1] = cur end cur = "" end
    for word in string.gmatch(text, "%S+") do
        while #word > Say.MAX do
            push()
            local cut = Say.MAX
            -- Back off continuation bytes (10xxxxxx) so a character stays whole.
            while cut > 1 and string.byte(word, cut + 1) and string.byte(word, cut + 1) >= 128 and string.byte(word, cut + 1) < 192 do
                cut = cut - 1
            end
            parts[#parts + 1] = string.sub(word, 1, cut)
            word = string.sub(word, cut + 1)
        end
        if cur == "" then cur = word
        elseif #cur + 1 + #word <= Say.MAX then cur = cur .. " " .. word
        else push(); cur = word end
    end
    push()
    return parts
end

-- The words sent, filled in, with what the filter panel's "Add to my whispers" holds
-- at the end (added after filling, so a % in it is never read as a token).
local function added(kind, text)
    local F = ns.Filters
    return F and F.Join(text, F.add[kind]) or text
end

function Say.Preview(r)
    return added("ask", Say.Fill(Say.AskMessage(), r))
end

function Say.InviteText(r)
    return added("invite", Say.Fill(Say.InviteMessage(), r))
end

-- The first whisper sent in the player's name asks first, once per account, showing
-- the exact words. go runs on Yes; No or closing it sends nothing.
local function firstSend(name, text, go)
    local root = DUI.DB.Root()
    if type(root.lfg) == "table" and root.lfg.sendOK == true then return go() end
    local shown = string.gsub(text, "|", "||")
    DUI.Widgets.Ask({
        key = "lfgFirstSend",
        title = L["Send a whisper?"],
        text = string.format(L["Daylight UI will whisper %s for you:"], name) .. "\n\n" .. shown,
        yes = L["Send"],
        onYes = function()
            if type(root.lfg) ~= "table" then root.lfg = {} end
            root.lfg.sendOK = true
            go()
        end,
    })
end

local function finish(r, done)
    if type(r) == "table" and r.id ~= nil then asked[r.id] = true end
    if done then DUI.SafeCall(done) end
end

-- Ask to Join: whispers the group's leader the Ask to Join message. When it can't go
-- (chat lockdown, a hidden name, too long) an empty whisper opens instead.
function Say.Ask(r, done)
    if type(r) ~= "table" or type(r.leader) ~= "table" or Say.Rest() > 0 then return false end
    local name = usable(r.leader.name)
    if not name then return false end   -- hidden: no one to whisper, not even by hand
    local text = Say.Preview(r)
    if not Say.CanSend(name, text) then
        Say.Send(name, text)
        finish(r, done)
        return true
    end
    firstSend(name, text, function()
        if Say.Send(name, text) then Say.Rested() end
        finish(r, done)
    end)
    return true
end

-- Invite: invites a player listed alone, then whispers the invite message, split at
-- spaces when it is long. The invite never waits on the whisper.
function Say.Invite(r, done)
    if type(r) ~= "table" or type(r.leader) ~= "table" or Say.Rest() > 0 then return false end
    local name = usable(r.leader.name)
    if not name then return false end
    ns.Data.Invite(name)
    Say.Rested()
    local text = Say.InviteText(r)
    local parts = Say.Split(text)
    if #parts == 0 or not Say.CanSend(name, parts[1]) then
        if done then DUI.SafeCall(done) end
        return true
    end
    firstSend(name, text, function()
        for _, part in ipairs(parts) do Say.Send(name, part) end
        if done then DUI.SafeCall(done) end
    end)
    return true
end
