-- Whispers and /who for the retail group finder's tests, a part of tests/lfgretail.lua.
--
-- V = LR.talk holds the state a test changes (LR.world{ talk = { ... } } sets it):
--   people (who a /who finds), total (how many the server found), slow (answers wait for
--   M.Answer), locked (chat lockdown: names, words and guids come secret), who (what the
--   client holds), off (the game's rule that switches the list off).
-- The game's own rules kept here:
--   * SendWho takes a click or a key. Its answer replaces the client's one list, then comes
--     as WHO_LIST_UPDATE.
--   * FriendsFrame hears that event even while it is shut: it turns to its Who tab and opens
--     (Mainline/FriendsFrame.lua, WhoList_Update).
--   * What you send comes back as CHAT_MSG_WHISPER_INFORM, with the other one's name and guid.
local stub = require("stub")

local M = {}
M.PEOPLE = {
    { fullName = "Thessaly-Ravencrest", fullGuildName = "Late Night Raiders", level = 90, raceStr = "Human", classStr = "Paladin", filename = "PALADIN", area = "Silvermoon City", gender = 3 },
    { fullName = "Bellamir", fullGuildName = "Second Breakfast", level = 88, raceStr = "Dwarf", classStr = "Mage", filename = "MAGE", area = "The Venomous Abyss", gender = 2 },
    { fullName = "Orwynne", fullGuildName = "", level = 89, raceStr = "Blood Elf", classStr = "Paladin", filename = "PALADIN", area = "Isle of Dorn", gender = 3 },
}
M.GUIDS = { ["Player-1-1"] = { "Druid", "DRUID", 90 }, ["Player-1-2"] = { "Death Knight", "DEATHKNIGHT", 89 }, ["Player-1-3"] = { "Paladin", "PALADIN", 90 } }

function M.Names(names)
    for _, k in ipairs({ "C_FriendList", "C_ChatInfo", "C_GameRules", "C_SocialUI", "C_PartyInfo", "FriendsFrame", "WhoFrame", "WhoFrame_GetDefaultWhoCommand", "GetPlayerInfoByGUID",
        "GetNormalizedRealmName", "ChatTypeInfo", "Ambiguate" }) do names[#names + 1] = k end
end

local function over(name, t) _G[name] = setmetatable(t, { __index = _G[name] }) end

function M.Fill(LR, spec)
    local V = { people = M.PEOPLE, who = {}, queue = {} }
    for k, v in pairs(spec or {}) do V[k] = v end
    LR.talk = V
    local function record(kind, ...) table.insert(LR.state.calls, { kind = kind, args = { ... } }) end
    local function answer(text)
        local name = text:match('^"(.*)"$')
        V.who = {}
        for _, p in ipairs(V.people) do if not name or p.fullName:lower():match("^[^%-]+") == name:lower() then V.who[#V.who + 1] = p end end
        stub.FireEvent("WHO_LIST_UPDATE")
    end
    function M.Answer() local text = table.remove(V.queue, 1); if text then answer(text) end end
    over("C_FriendList", {
        SendWho = function(text, origin)
            if not stub.HardwareOnly("C_FriendList.SendWho") then return end
            record("SendWho", text, origin)
            V.queue[#V.queue + 1] = text
            if not V.slow then C_Timer.After(0, M.Answer) end
        end,
        GetNumWhoResults = function() return #V.who, V.total or #V.who end,
        GetWhoInfo = function(i) return V.who[i] end,
        SetWhoToUi = function(on) V.toUi = on end,
        AddIgnore = function(name) record("AddIgnore", name) end,
    })
    over("C_ChatInfo", {
        InChatMessagingLockdown = function() return V.locked == true end,
        SendChatMessage = function(text, kind, _, to)
            assert(#text <= 255, "too long")
            record("SendChatMessage", text, kind, to)
            C_Timer.After(0, function() M.Say(to, text, V.guidOf and V.guidOf[to] or "", true) end)
        end,
    })
    over("C_GameRules", { IsGameRuleActive = function(rule) return V.off == true and rule == Enum.GameRule.IngameWhoListDisabled end })
    over("C_SocialUI", { IsSystemEnabled = function() return V.social == true end })
    over("C_PartyInfo", { InviteUnit = function(name) record("InviteUnit", name) end })
    Enum.GameRule = Enum.GameRule or {}
    Enum.GameRule.IngameWhoListDisabled = Enum.GameRule.IngameWhoListDisabled or 9001
    Enum.SocialWhoOrigin = Enum.SocialWhoOrigin or { Unknown = 0, Social = 1, Chat = 2, Item = 3 }
    _G.Ambiguate = function(name) return (name:gsub("%-.*$", "")) end
    _G.GetNormalizedRealmName = function() return "Draenor" end
    _G.GetPlayerInfoByGUID = function(guid)
        local g = M.GUIDS[stub.Plain(guid)]
        if not g then return nil end
        if issecretvalue(guid) then return stub.Secret(g[1]), stub.Secret(g[2]), "", "", 2, "", "", stub.Secret(g[3]) end
        return g[1], g[2], "", "", 2, "", "", g[3]
    end
    _G.ChatTypeInfo = _G.ChatTypeInfo or { WHISPER = { r = 1, g = 0.5, b = 1 }, WHISPER_INFORM = { r = 1, g = 0.5, b = 1 } }
    _G.WhoFrame_GetDefaultWhoCommand = function() return 'z-"Silvermoon City" 87-90' end
    -- Window first: its Who tab stands inside it.
    local friends = CreateFrame("Frame", "FriendsFrame", UIParent)
    _G.FriendsFrame = friends
    friends:Hide()
    _G.WhoFrame = CreateFrame("Frame", "WhoFrame", friends)
    WhoFrame:Hide()
    friends:RegisterEvent("WHO_LIST_UPDATE")
    friends:SetScript("OnEvent", function()
        if V.social then return end
        WhoFrame:Show()
        friends:Show()
    end)
end

local line = 0
-- One whisper as the client sends it. mine: your own, coming back.
function M.Say(name, text, guid, mine)
    line = line + 1
    local s = M.secret or function(v) return v end
    stub.FireEvent(mine and "CHAT_MSG_WHISPER_INFORM" or "CHAT_MSG_WHISPER", s(text), s(name), "", "", s(name), "", 0, 0, "", 0, line, s(guid or ""))
end
-- One that comes in a chat lockdown.
function M.Hidden(name, text, guid)
    M.secret = stub.Secret
    M.Say(name, text, guid)
    M.secret = nil
end

return M
