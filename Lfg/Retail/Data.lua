-- Retail's group finder: which pages there are, which are locked and why, and which one
-- the game asked for when one of its keys, links or NPCs opened its window.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L

local Retail = {}
ns.Retail = Retail
if not DUI.IS_RETAIL then return end
Retail.Pages = {}   -- a page's own file fills in { build, fill, badge }

local Data = {}
Retail.Data = Data

Data.CUSTOM = 6        -- the "Custom" category, last in the game's list and shared with PvP
Data.DUNGEONS = 2      -- the category a first visit to Premade Groups opens on
Data.RAIDS = 3

-- fn's answers, or nothing when the client hasn't got it.
local function ask(space, name, ...)
    local t = _G[space]
    local fn = type(t) == "table" and t[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b = DUI.SafeReturn(fn, ...)
    if ok then return a, b end
end

local function global(name, ...)
    local fn = _G[name]
    if type(fn) == "function" then return fn(...) end
end

-- A listing alone makes the game say you're in a group, of one.
function Data.Grouped() return (global("GetNumGroupMembers") or 0) > 1 end
function Data.Listed() return ask("C_LFGList", "HasActiveEntryInfo") == true end
function Data.Remix() return global("PlayerIsTimerunning") == true end


-- A new character in the game's tutorial, whose arrows point into the game's window.
function Data.Tutorial() return ask("C_PlayerInfo", "IsPlayerNPERestricted") == true end

-- The game points out premade groups once per account, and remembers that it did.
local SEEN = "closedInfoFramesAccountWide"
function Data.FindIsNew()
    local bit = Enum.FrameTutorialAccount and Enum.FrameTutorialAccount.LFGList
    return bit ~= nil and ask("C_CVar", "GetCVarBitfield", SEEN, bit) == false
end
function Data.FindSeen() ask("C_CVar", "SetCVarBitfield", SEEN, Enum.FrameTutorialAccount.LFGList, true) end

function Data.KeysOpen()
    local top = global("GetMaxLevelForPlayerExpansion")
    return type(top) == "number" and UnitLevel("player") >= top and not Data.Remix()
end

function Data.PlunderOn()
    local queues, none = ask("C_GameRules", "GetCurrentEventRealmQueues"), Enum.EventRealmQueues and Enum.EventRealmQueues.None
    return queues ~= nil and queues ~= none and ask("C_LobbyMatchmakerInfo", "GetQueueFromMainlineEnabled") == true
end

-- The server's list of categories for one side of the game's window ("PvE", "PvP").
function Data.Categories(side)
    local F = Enum.LFGListFilter
    local filter = F[side]
    if side == "PvE" and Data.Remix() then filter = bit.band(filter, F.Timerunning) end
    local out = {}
    for _, id in ipairs(ask("C_LFGList", "GetAvailableCategories", filter) or {}) do
        local info = ask("C_LFGList", "GetLfgCategoryInfo", id)
        if type(info) == "table" then out[#out + 1] = { id = id, name = info.name, split = info.separateRecommended == true } end
    end
    return out
end

-- Why a page can't be used, in the game's words, or nil when it can.
local GATES = {
    dungeons = { "C_LFGInfo", "CanPlayerUseLFD" },
    raidfinder = { "C_LFGInfo", "CanPlayerUseLFR" },
    scenarios = { "C_LFGInfo", "CanPlayerUseScenarioFinder" },
    find = { "C_LFGInfo", "CanPlayerUsePremadeGroup" },
    group = { "C_LFGInfo", "CanPlayerUsePremadeGroup" },
    rated = { "C_PvP", "CanPlayerUseRatedPVPUI" },
    training = { "C_PvP", "CanPlayerUseTrainingGroundsUI" },
}

-- "find:2" is the find page on a category: its kind, and the category.
function Data.Kind(id)
    local kind, rest = string.match(id, "^(%a+):(.+)$")
    return kind or id, tonumber(rest) or rest
end

function Data.Locked(id)
    local kind = Data.Kind(id)
    if kind == "keys" then
        if ask("C_MythicPlus", "IsMythicPlusActive") == false then return MYTHIC_PLUS_TAB_DISABLE_TEXT end
        return nil
    end
    if kind == "plunder" then
        if global("IsTrialAccount") or global("IsVeteranTrialAccount") then return WOWLABS_SUB_REQUIRED end
        if Data.Tutorial() then return FEATURE_NOT_YET_AVAILABLE end
        return nil
    end
    local gate = GATES[kind]
    if not gate then return nil end
    local can, why = ask(gate[1], gate[2])
    if can ~= false then return nil end
    return type(why) == "string" and why ~= "" and why or FEATURE_NOT_YET_AVAILABLE or L["Not available yet."]
end

-- The pictures: the game's own icons, by file id.
local ICONS = {
    dungeons = 7467179, raidfinder = 8039391, scenarios = "Interface\\Icons\\Icon_Scenarios", quick = 791650,
    rated = 460867, training = 136322, keys = 7479112,
    whispers = DUI.MEDIA .. "ui-chat.png", who = DUI.MEDIA .. "ui-search.png",
}
local FIND_ICONS = { [1] = 7852000, [2] = 7956176, [3] = 8280895, [121] = 8164250, [6] = 2178734, pvp = 460871 }

function Data.FindIcon(category) return FIND_ICONS[category] or FIND_ICONS[Data.CUSTOM] end

function Data.ClassIcon(tex)
    local file, l, r, t, b = DUI.Style.ClassIcon(select(2, UnitClass("player")), "player")
    tex:SetTexture(file)
    tex:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
end

local NAMES = {
    dungeons = function() return L["Dungeons"] end,
    raidfinder = function() return RAID_FINDER_PVEFRAME or L["Raid Finder"] end,
    scenarios = function() return SCENARIOS_PVEFRAME or L["Scenarios"] end,
    quick = function() return PVP_TAB_HONOR or L["Quick Match"] end,
    rated = function() return PVP_TAB_CONQUEST or L["Rated"] end,
    training = function() return PVP_TAB_TRAINING_GROUNDS or L["Training Grounds"] end,
    plunder = function() return WOW_LABS_PLUNDERSTORM_CATEGORY or L["Plunderstorm"] end,
    group = function() return L["My group"] end,
    keys = function() return L["Mythic+"] end,
    whispers = function() return L["Whispers"] end,
    who = function() return WHO or L["Who"] end,
}

local function badge(id)
    local def = Retail.Pages[Data.Kind(id)]
    if not (def and def.badge) then return nil end
    local ok, v = DUI.SafeReturn(def.badge, id)
    return ok and v or nil
end
Data.Badge = badge

-- The rail, top to bottom: the game's pages in the game's order. Mythic+ stands higher than
-- the game's last tab does, because many players open the window for it.
function Data.Rail()
    local out = {}
    local function head(text) out[#out + 1] = { head = text } end
    local function page(id, name, icon)
        local why = Data.Locked(id)
        out[#out + 1] = { id = id, text = name or NAMES[id](), icon = icon or ICONS[id], dim = why ~= nil, tip = why,
            value = why == nil and badge(id) or nil }
        return out[#out]
    end
    local remix = Data.Remix()

    head(L["Queue up"])
    page("dungeons")
    if Data.KeysOpen() then page("keys") end
    if ask("GameRulesUtil", "ScenariosEnabled") then page("scenarios") end
    page("raidfinder")
    if not remix then
        page("quick")
        page("rated")
        page("training")
        if Data.PlunderOn() then
            local e = page("plunder")
            e.icon, e.atlas = nil, "plunderstorm-pvpqueue-catergory-icon"   -- the game's own spelling
        end
    end

    head(L["Find a group"])
    local custom
    local new = Data.FindIsNew() and Data.Locked("find") == nil
    for _, c in ipairs(Data.Categories("PvE")) do
        if c.id == Data.CUSTOM then custom = c
        else
            local e = page("find:" .. c.id, c.name, FIND_ICONS[c.id] or FIND_ICONS[Data.CUSTOM])
            if new and c.id == Data.DUNGEONS then
                e.value, e.tip = e.value or { text = NEW or L["New"], ink = "pop", quiet = true }, LFG_LIST_TUTORIAL_ALERT
            end
        end
    end
    if not remix then page("find:pvp", PVP_TAB_GROUPS or L["PvP groups"], FIND_ICONS.pvp) end
    if custom then page("find:" .. custom.id, custom.name, FIND_ICONS[custom.id]) end

    head(L["You"])
    page("group").paint = Data.ClassIcon
    for _, id in ipairs({ "whispers", "who" }) do page(id).bare = true end
    return out
end

-- Which side of the game's window a page belongs to, by the name of the game's panel.
local PVP = { quick = true, rated = true, training = true, plunder = true }
local PVE = { dungeons = true, raidfinder = true, scenarios = true }
function Data.On(id, panel)
    local kind, cat = Data.Kind(id)
    if panel == "ChallengesFrame" then return kind == "keys" end
    if panel == "PVPUIFrame" then return PVP[kind] == true or cat == "pvp" end
    if panel == "GroupFinderFrame" then return PVE[kind] == true or kind == "group" or (kind == "find" and cat ~= "pvp") end
    return false
end

-- The game's page frames as pages of this window. Its premade pages stand for every
-- category, and for your own listing.
local FRAMES = {
    LFDParentFrame = "dungeons", RaidFinderFrame = "raidfinder", ScenarioFinderFrame = "scenarios",
    HonorFrame = "quick", ConquestFrame = "rated", TrainingGroundsFrame = "training", PlunderstormFrame = "plunder",
    LFGListPVEStub = "premade", LFGListPVPStub = "premade",
}

function Data.FrameName(sel)
    if type(sel) == "string" then return sel end
    return type(sel) == "table" and type(sel.GetName) == "function" and sel:GetName() or nil
end

-- What the game was asked for (PVEFrame_ShowFrame's own arguments) as a page.
-- last: the last page shown on each side.
function Data.Target(panel, sel, last)
    if panel == nil then return nil end
    if panel == "ChallengesFrame" then return Data.KeysOpen() and "keys" or nil end
    local page = FRAMES[Data.FrameName(sel) or ""]
    if page == "premade" then
        if Data.Listed() then return "group" end
        if panel == "PVPUIFrame" then return "find:pvp" end
        -- The minimap eye goes back to the side you signed up on.
        if last.any == "find:pvp" and Retail.Groups.OutIn("pvp") > 0 then return last.any end
        return last.find or "find:" .. Data.DUNGEONS
    end
    return page or last[panel] or (panel == "PVPUIFrame" and "quick") or Data.Default()
end

-- Is the page already what the game was asked for? Its own rule: another side or
-- another page switches, the same one closes.
function Data.Same(id, panel, sel)
    if panel == nil then return true end
    if not Data.On(id, panel) then return Data.Kind(id) == "group" and FRAMES[Data.FrameName(sel) or ""] == "premade" end
    local page = FRAMES[Data.FrameName(sel) or ""]
    if page == nil then return true end
    local kind = Data.Kind(id)
    if page == "premade" then return kind == "find" or kind == "group" end
    return kind == page
end

-- The page to open on when none was asked for (GroupFinderFrame_ShowGroupFrame).
function Data.Default()
    if Data.Locked("dungeons") == nil then return "dungeons" end
    return "find:" .. Data.DUNGEONS
end

-- What the game's own window shows now, in the words its functions take.
function Data.GameAt()
    local g = _G.PVEFrame
    local panel = g and ({ "GroupFinderFrame", "PVPUIFrame", "ChallengesFrame" })[g.activeTabIndex or 0]
    if not panel then return nil end
    local frame = _G[panel]
    local sel = panel == "PVPUIFrame" and _G.PVPQueueFrame and PVPQueueFrame.selection or frame and frame.selection
    return panel, sel
end
