-- Retail's talent loadouts, the game's own (saved on its servers, shared with
-- its talent window): pick one, make, rename, delete, import and share them,
-- and the starter build. Picking one learns its talents at once when the game
-- can; with points left over or something in the way it waits for Apply.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L
local W = DUI.Widgets

local Loadouts = {}
ns.Loadouts = Loadouts

Loadouts.WIDTH = 210
Loadouts.SEARCH = 180
Loadouts.NAME_MAX = 30   -- the game's own box takes no more

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return select(2, DUI.SafeReturn(fn, ...))
end

local function CT() return type(C_ClassTalents) == "table" and C_ClassTalents or {} end
local function traits() return type(C_Traits) == "table" and C_Traits or {} end
local function config() return ns.TalentData.ConfigID() end
local function specID() return type(PlayerUtil) == "table" and call(PlayerUtil.GetCurrentSpecID) or nil end
local function say(text, bad) if text then ns.Builds.Say(text, bad) end end

-- The starter build's stand-in id, and what LoadConfig answers.
function Loadouts.Starter()
    local T = type(Constants) == "table" and Constants.TraitConsts
    return type(T) == "table" and T.STARTER_BUILD_TRAIT_CONFIG_ID or -2
end
local function results()
    local E = type(Enum) == "table" and Enum.LoadConfigResult
    if type(E) == "table" then return E end
    return { Error = 0, NoChangesNecessary = 1, LoadInProgress = 2, Ready = 3 }
end

local function info(id)
    local c = call(traits().GetConfigInfo, id)
    return type(c) == "table" and c or nil
end

function Loadouts.Name(id)
    if id == nil then return TALENT_FRAME_DROP_DOWN_DEFAULT or L["Not saved"] end
    if id == Loadouts.Starter() then return TALENT_FRAME_DROP_DOWN_STARTER_BUILD or L["Starter build"] end
    local c = info(id)
    return c and c.name or ""
end

-- This spec's saved loadouts, in the game's order.
function Loadouts.List()
    local spec = specID()
    local ids = spec and call(CT().GetConfigIDsBySpecID, spec)
    return type(ids) == "table" and ids or {}
end

local function saved(id)
    for _, have in ipairs(Loadouts.List()) do if have == id then return true end end
    return false
end

local function starterOn() return call(CT().GetStarterBuildActive) == true and not Loadouts.leaving end

-- The loadout in use, or the one picked and waiting for Apply. nil is the
-- game's default: talents that belong to no loadout.
function Loadouts.Selected()
    if Loadouts.picked then return Loadouts.picked end
    if starterOn() then return Loadouts.Starter() end
    if Loadouts.leaving then return nil end
    local spec = specID()
    local id = spec and call(CT().GetLastSelectedSavedConfigID, spec)
    return id and saved(id) and id or nil
end

local function remember(id)
    local spec = specID()
    if spec and id ~= config() then call(CT().UpdateLastSelectedSavedConfigID, spec, id) end
end

-- The game stops steering you by the starter build. It drops anything staged,
-- so this waits until the changes are in.
local function leaveStarter()
    if not Loadouts.leaving then return end
    Loadouts.leaving = nil
    call(CT().SetStarterBuildActive, false)
end

-- After an Apply or a load: id is the loadout it went to.
function Loadouts.Committed(ok, id)
    if ok then
        leaveStarter()
        Loadouts.picked, Loadouts.loading = nil, nil
        if id == nil then return end
        if id ~= Loadouts.Starter() then remember(id) end
        return
    end
    -- A load cut short (moving) goes back to what was there.
    if Loadouts.loading then
        Loadouts.loading, Loadouts.picked, Loadouts.leaving = nil, nil, nil
        call(traits().RollbackConfig, config())
    end
end

-- Undo gives up the picked loadout too.
function Loadouts.Undone() Loadouts.picked, Loadouts.leaving = nil, nil end

-- quiet: a loadout just made or imported, which the game may be loading itself.
local function load(id, quiet)
    if ns.Spend.committing then return false end
    local R, result, why = results(), nil, nil
    if id == Loadouts.Starter() then
        if call(CT().GetHasStarterBuild) ~= true then return false end
        Loadouts.leaving = nil
        result = call(CT().SetStarterBuildActive, true)
    else
        if starterOn() then Loadouts.leaving = true end
        result, why = call(CT().LoadConfig, id, true)
    end
    if result == R.NoChangesNecessary then
        Loadouts.picked = nil
        leaveStarter()
        if id ~= Loadouts.Starter() then remember(id) end
    elseif result == R.LoadInProgress then
        Loadouts.picked, Loadouts.loading = id, true
        ns.Spend.Begin(nil, id)
    elseif result == R.Ready then
        Loadouts.picked = id
    else
        Loadouts.leaving, Loadouts.picked = nil, nil
        call(traits().RollbackConfig, config())
        if not quiet then say(type(why) == "string" and why ~= "" and why or L["That loadout can't be used right now."], true) end
        if ns.Talents then ns.Talents.Soon() end
        return false
    end
    if ns.Talents then ns.Talents.Soon() end
    return true
end

local function ask(key, text, yes, onYes)
    W.Ask({ key = key, text = text, yes = yes or CONTINUE or L["Continue"], no = CANCEL or L["Cancel"], onYes = onYes })
end

-- Points waiting for Apply would be lost, and so would talents saved in no
-- loadout: both are asked first, as the game does.
function Loadouts.Load(id)
    if id == Loadouts.Selected() and not ns.Spend.HasChanges() then return end
    if InCombatLockdown() then return say(ERR_NOT_IN_COMBAT or L["Not in combat."], true) end
    if ns.Spend.committing then return say(L["Wait for the talents being applied."], true) end
    local locked, why = ns.Spend.Locked()
    if locked then return say(why or L["That loadout can't be used right now."], true) end
    local function go() load(id) end
    local function unsaved()
        if Loadouts.Selected() ~= nil then return go() end
        ask("loadoutDefault", TALENT_FRAME_CONFIRM_LEAVE_DEFAULT_LOADOUT
            or L["These talents aren't saved in a loadout and will be lost. Go on?"], nil, go)
    end
    if ns.Spend.HasChanges() then
        return ask("loadoutChanges", TALENT_FRAME_CONFIRM_CLOSE or L["Changes you haven't applied will be lost. Go on?"], nil, function()
            ns.Spend.Undo()
            unsaved()
        end)
    end
    unsaved()
end

-- Learning something other than the starter build's next talent leaves the
-- build. Asked once; go() then learns it.
function Loadouts.Strays(nodeID, entryID)
    if not starterOn() then return false end
    local node, entry = call(CT().GetNextStarterBuildPurchase)
    return (node ~= nil and node ~= nodeID) or (entryID ~= nil and entry ~= nil and entry ~= entryID)
end

function Loadouts.AskLeave(go)
    ask("starterBuild", TALENT_FRAME_CONFIRM_STARTER_DEVIATION or L["This leaves the starter build. Go on?"], nil, function()
        Loadouts.leaving = true
        go()
        if ns.Talents then ns.Talents.Soon() end
    end)
end

-- ---------------------------------------------------------------------
-- New, rename, delete, import, share
-- ---------------------------------------------------------------------

local function full()
    if call(CT().CanCreateNewConfig) ~= false then return false end
    say(TALENT_FRAME_NEW_LOADOUT_DISABLED_TOOLTIP or L["You have as many loadouts as the game keeps: delete one first."], true)
    return true
end

function Loadouts.New()
    if full() then return end
    W.Prompt(L["Name the new loadout"], "", function(name)
        if call(CT().RequestNewConfig, string.sub(name, 1, Loadouts.NAME_MAX * 4)) ~= true then
            say(L["The game didn't take that name."], true)
        end
    end)
end

function Loadouts.Import()
    if full() then return end
    W.Ask({ key = "loadoutImport", text = L["Paste a loadout string"], yes = CONTINUE or L["Continue"], no = CANCEL or L["Cancel"],
        input = { hint = L["Loadout string"] }, onYes = function(text)
            local entries, why = ns.LoadoutString.Entries(text, config())
            if not entries then return say(why, true) end
            W.Prompt(L["Name the new loadout"], "", function(name)
                local ok, err = call(CT().ImportLoadout, config(), entries, name, text)
                if ok ~= true then say(type(err) == "string" and err ~= "" and err or LOADOUT_ERROR_IMPORT_FAILED or L["That loadout couldn't be imported."], true) end
            end)
        end })
end

-- Only whole, applied talents can be shared.
local function unshared()
    if ns.Spend.HasChanges() or call(CT().HasUnspentTalentPoints) == true or call(CT().HasUnspentHeroTalentPoints) == true then
        say(TALENT_FRAME_EXPORT_LOADOUT_DISABLED_TOOLTIP or L["Spend and apply every point first."], true)
        return true
    end
    return false
end

function Loadouts.Copy()
    if unshared() then return end
    W.Ask({ key = "loadoutCopy", text = L["Press Ctrl+C to copy your loadout"], yes = CLOSE or L["Close"], no = false,
        input = { initial = ns.LoadoutString.Encode(config()) or "", locked = true } })
end

function Loadouts.Link()
    if unshared() then return end
    local text = ns.LoadoutString.Encode(config())
    if not text then return end
    local name, token = UnitClass("player")
    local spec = type(PlayerUtil) == "table" and call(PlayerUtil.GetSpecName) or ""
    local label = string.format(TALENT_BUILD_CHAT_LINK_TEXT or "%s %s", spec, name or "")
    local r, g, b = DUI.Style.RawClassColor(token)
    local hex = DUI.Win.Parts.Hex(r and { r, g, b } or DUI.Style.INK.VALUE)
    local link = string.format("%s|Htalentbuild:%d:%d:%s|h[%s]|h|r", hex, specID() or 0, UnitLevel("player") or 0, text, label)
    DUI.Pad.Share(link, ns.Talents.page and ns.Talents.page.builds)
end

function Loadouts.Rename(id)
    W.Prompt(L["Rename the loadout"], Loadouts.Name(id), function(name)
        if name ~= Loadouts.Name(id) then call(CT().RenameConfig, id, name) end
        Loadouts.Paint()
    end)
end

function Loadouts.Delete(id)
    local words = HUD_ClASS_TALENTS_EDIT_LOADOUT_CONFIRM_DELETE or L["Delete the loadout %s?"]
    ask("loadoutDelete", string.format(words, Loadouts.Name(id)), DELETE or L["Delete"], function() call(CT().DeleteConfig, id) end)
end

-- Sharing replaces the loadout's own bars, so the game asks before it.
function Loadouts.Shared(id)
    local c = info(id)
    if not c then return end
    if c.usesSharedActionBars then return call(CT().SetUsesSharedActionBars, id, false) end
    ask("loadoutBars", HUD_ClASS_TALENTS_EDIT_LOADOUT_CONFIRM_SHARED_ACTION_BARS
        or L["This loadout's own action bars are replaced by the shared ones. Go on?"], ACCEPT or L["Accept"],
        function() call(CT().SetUsesSharedActionBars, id, true) end)
end

-- ---------------------------------------------------------------------
-- The button and its menu
-- ---------------------------------------------------------------------

function Loadouts.EditMenu(owner, id)
    local c = info(id)
    if not c then return end
    local values = { name = c.name, rename = L["Rename..."], delete = L["Delete..."],
        bars = c.usesSharedActionBars and L["Use its own action bars"] or L["Share action bars with other loadouts..."] }
    W.OpenMenu(owner, { "name", "rename", "bars", "delete" }, values, nil, function(k)
        if k == "rename" then Loadouts.Rename(id)
        elseif k == "bars" then Loadouts.Shared(id)
        elseif k == "delete" then Loadouts.Delete(id) end
    end, 280, { titles = { name = true } })
end

function Loadouts.Menu(owner)
    if ns.Spend.committing then return say(L["Wait for the talents being applied."], true) end
    local keys, values = {}, {}
    local function add(k, text) keys[#keys + 1] = k; values[k] = text end
    local list = Loadouts.List()
    for _, id in ipairs(list) do add(id, Loadouts.Name(id)) end
    if call(CT().GetHasStarterBuild) == true then add(Loadouts.Starter(), Loadouts.Name(Loadouts.Starter())) end
    add("more", L["More"])
    add("new", L["New loadout..."])
    add("import", L["Import..."])
    add("copy", L["Copy the loadout string..."])
    add("link", L["Link in chat"])
    if #list > 0 then add("edit", L["Rename or delete..."]) end
    W.OpenMenu(owner, keys, values, Loadouts.Selected(), function(k)
        if type(k) == "number" then Loadouts.Load(k)
        elseif k == "new" then Loadouts.New()
        elseif k == "import" then Loadouts.Import()
        elseif k == "copy" then Loadouts.Copy()
        elseif k == "link" then Loadouts.Link()
        elseif k == "edit" then
            local names = {}
            for _, id in ipairs(list) do names[id] = Loadouts.Name(id) end
            W.OpenMenu(owner, list, names, nil, function(id) Loadouts.EditMenu(owner, id) end, 240)
        end
    end, 240, { titles = { more = true }, more = { edit = true },
        onRightClick = function(k) if type(k) == "number" and k ~= Loadouts.Starter() then Loadouts.EditMenu(owner, k) end end })
end

function Loadouts.Paint()
    local page = ns.Talents and ns.Talents.page
    local b = page and page.builds
    if not (b and b.SetLabel) then return end
    b.SetLabel(string.format(L["Loadout: %s"], Loadouts.Name(Loadouts.Selected())), Loadouts.WIDTH)
    b:SetWidth(Loadouts.WIDTH)
    b.SetOff(ns.Spend.committing ~= nil)
end

function Loadouts.Build(page)
    page.search:SetWidth(Loadouts.SEARCH)
    local b = W.MenuButton(page, "")
    b.text:SetPoint("RIGHT", b.chevron, "LEFT", -6, 0)
    b.text:SetWordWrap(false)
    b:SetPoint("RIGHT", page.search, "LEFT", -16, 0)
    b:SetScript("OnClick", function(self) Loadouts.Menu(self) end)
    b:HookScript("OnEnter", function(self)
        W.Tooltip(self, Loadouts.Name(Loadouts.Selected()), L["Click to pick a loadout. Right-click one in the list to rename or delete it."])
    end)
    b:HookScript("OnLeave", function() W.HideTooltip() end)
    page.builds = b
    Loadouts.Paint()
end

if DUI.IS_RETAIL then
    -- A loadout just made or imported. The game's own window sits hidden behind
    -- this one and loads it as well when it is listening, so look again a frame
    -- later and only load what nobody did.
    local function made(id)
        Loadouts.made = nil
        DUI.Soon(function()
            if Loadouts.Selected() == id or ns.Spend.committing or ns.Spend.HasChanges() then
                if ns.Talents then ns.Talents.Soon() end
                return
            end
            load(id, true)
        end)()
    end
    DUI.RegisterEvent("TRAIT_CONFIG_CREATED", function(_, c)
        if type(c) ~= "table" or not (ns.Talents and ns.Talents.page) then return end
        local combat = type(Enum) == "table" and Enum.TraitConfigType and Enum.TraitConfigType.Combat or 1
        if c.type ~= combat or not c.ID then return end
        if call(CT().IsConfigPopulated, c.ID) == false then Loadouts.made = c.ID else made(c.ID) end
    end)
    DUI.RegisterEvent("TRAIT_CONFIG_UPDATED", function(_, id)
        if Loadouts.made ~= nil and id == Loadouts.made then made(id) end
        if ns.Talents then ns.Talents.Soon() end
    end)
    DUI.RegisterEvent("TRAIT_CONFIG_DELETED", function(_, id)
        local spec = specID()
        if spec and id and call(CT().GetLastSelectedSavedConfigID, spec) == id then call(CT().UpdateLastSelectedSavedConfigID, spec, nil) end
        if Loadouts.picked == id then Loadouts.picked = nil end
        if ns.Talents then ns.Talents.Soon() end
    end)
    for _, e in ipairs({ "TRAIT_CONFIG_LIST_UPDATED", "SELECTED_LOADOUT_CHANGED" }) do
        DUI.RegisterEvent(e, function() if ns.Talents then ns.Talents.Soon() end end)
    end
    -- Another spec has its own loadouts.
    DUI.RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED", function()
        Loadouts.picked, Loadouts.loading, Loadouts.leaving = nil, nil, nil
        if ns.Talents then ns.Talents.stale = true; ns.Talents.Soon() end
    end)
end
