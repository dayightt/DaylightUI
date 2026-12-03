local stub = require("stub")
local PW = require("craftworld")

-- The profession window next to the game's own (Blizzard_ProfessionsCrafting.lua,
-- Blizzard_ProfessionsRecipeList.lua, Blizzard_ProfessionsRecipeSchematicForm.lua,
-- Blizzard_ProfessionsRecipeTracker.lua): what its buttons, rows and slots do
-- that Daylight UI's window has to do too.

local function load(spec)
    stub.Load({ before = PW.world(spec) })
    return stub.craft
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

local function open(ns, skillLine)
    PW.Open(skillLine or 197)
    frame(20)
    return ns.Window.frame
end

local function page(ns) return ns.Window.frame.pages.recipes end

local function shown(stack, field)
    local out = {}
    for _, b in ipairs(stack.used) do
        if b:IsShown() and b[field] then out[#out + 1] = b end
    end
    return out
end

local function names(ns)
    local out = {}
    for _, b in ipairs(shown(page(ns).list.stack, "lineSpec")) do out[#out + 1] = b.name:GetText() end
    return table.concat(out, ", ")
end

-- A GameTooltip that keeps its lines.
local function tooltip()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    function tip:SetOwner(o) self.__owner = o; self.__lines = {} end
    function tip:GetOwner() return self.__owner end
    function tip:IsOwned(o) return self.__owner == o end
    tip.__lines = {}
    function tip:AddLine(t) self.__lines[#self.__lines + 1] = tostring(t) end
    function tip:AddDoubleLine(a, b) self.__lines[#self.__lines + 1] = tostring(a) .. " " .. tostring(b) end
    function tip.Text() return table.concat(tip.__lines, " | ") end
    return tip
end

local function texts(stack)
    local out = {}
    for _, b in ipairs(stack.used) do
        if b:IsShown() and b.text and not b.isSection and not b.lineSpec then out[#out + 1] = b.text:GetText() or "" end
    end
    return table.concat(out, "\n")
end

local function create(ns) return ns.Make.foot.buttons[1] end

-- ValidateCraftRequirements: a requirement not met (no fire, no anvil) turns
-- Create off, and the off button's hover says why in red (SetCreateButtonTooltipText).
T.test("craft game: Create stays off without the fire a recipe needs, and its hover says why", function()
    local ns = load()
    local tip = tooltip()
    open(ns, 185)
    T.eq(ns.Window.Picked(), 2538)
    local b = create(ns)
    T.truthy(b:IsShown())
    T.eq(b.off, true, "no fire: Create is off though the materials are there")
    stub.MouseEnter(b)
    T.truthy(tip:IsShown(), "an off button still shows why on hover")
    T.truthy(tip.Text():find(PROFESSIONS_MISSING_REQUIREMENT or "Missing requirement", 1, true), tip.Text())
    stub.MouseLeave(b)
    PW.Press(b)
    T.eq(#PW.Calls("CraftRecipe"), 0, "a press makes nothing")
    -- Walking up to a fire sends no event: Create comes back on its own, as the
    -- game's page checks every 0.75 s.
    PW.state.profs[3].recipes[1].requires[1].met = true
    frame(5)
    T.falsy(create(ns).off, "at the fire: Create is on")
    local all = texts(page(ns).recipe.stack)
    T.truthy(all:find("Cooking Fire", 1, true), all)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft game: an off Create says the materials are short, or the cooldown", function()
    local ns = load()
    local tip = tooltip()
    open(ns)
    ns.List.lines[104]:Click()
    frame(5)
    local b = create(ns)
    T.eq(b.off, true)
    stub.MouseEnter(b)
    T.truthy(tip.Text():find(PROFESSIONS_INSUFFICIENT_REAGENTS or "Missing materials", 1, true), tip.Text())
    stub.MouseLeave(b)
    PW.Cooldown(102, 3600)
    ns.List.lines[102]:Click()
    frame(5)
    b = create(ns)
    T.eq(b.off, true, "on cooldown")
    stub.MouseEnter(b)
    T.truthy(tip.Text():find(PROFESSIONS_RECIPE_COOLDOWN or "On cooldown", 1, true), tip.Text())
    stub.MouseLeave(b)
end)

-- A recipe the game says is disabled: the reason in red under its name, Create off,
-- the row dimmed with the reason on its hover (the game's lock icon).
T.test("craft game: a disabled recipe says why, dimmed, and can't be made", function()
    local profs = PW.Sample()
    profs[1].recipes[2].disabled = "Requires a Legacy perk"
    local ns = load({ profs = profs })
    local tip = tooltip()
    open(ns)
    T.eq(ns.Window.Picked(), 102)
    local all = texts(page(ns).recipe.stack)
    T.truthy(all:find("Requires a Legacy perk", 1, true), all)
    T.eq(create(ns).off, true, "Create is off")
    local row = ns.List.lines[102]
    row:GetScript("OnEnter")(row)
    T.truthy(tip.Text():find("Requires a Legacy perk", 1, true), "the row's hover: " .. tip.Text())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- abilityVerb (a recipe's own word) beats alternateVerb; abilityAllVerb names
-- Create All (ValidateControls).
T.test("craft game: a recipe's own verb names Create and Create All", function()
    local profs = PW.Sample()
    profs[1].recipes[2].verb = "Weave"
    profs[1].recipes[2].allVerb = "Weave all"
    local ns = load({ profs = profs })
    open(ns)
    T.eq(create(ns).text:GetText(), "Weave")
    T.truthy(ns.Make.foot.buttons[2].text:GetText():find("Weave all", 1, true), ns.Make.foot.buttons[2].text:GetText())
end)

-- numSkillUps > 1 on an orange recipe (PROFESSIONS_SKILL_UP_OPTIMAL).
T.test("craft game: an orange recipe worth more than one point says how many", function()
    local profs = PW.Sample()
    profs[1].recipes[1].skillUps = 3
    local ns = load({ profs = profs })
    open(ns)
    ns.List.lines[101]:Click()
    frame(5)
    local top = shown(page(ns).recipe.stack, "lineSpec")[1]
    T.truthy(top.sub:GetText():find("3", 1, true), top.sub:GetText())
end)

-- Professions.OnRecipeListSearchTextChanged: "~N" is N +- 2, "A-B" or "A" a level
-- range, by the made item's level. A material's name finds what uses it.
T.test("craft game: the search takes a level range and a material's name", function()
    local ns = load()
    open(ns)
    ns.List.Search("Silk Cloth")
    T.eq(names(ns), "Bolt of Silk Cloth, Azure Silk Hood", "a material's name finds the recipes using it")
    ns.List.Search("40-50")
    T.eq(names(ns), "Azure Silk Hood", "by the made item's level")
    ns.List.Search("~10")
    T.eq(names(ns), "Brown Linen Shirt")
    ns.List.Search("")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- HandleFixedReagentLink: Shift on a material with no chat box open searches the
-- list for it (Professions.ReagentClicked).
T.test("craft game: Shift-click a material with no chat box open searches the list for it", function()
    local ns = load()
    open(ns)
    ns.List.lines[103]:Click()
    frame(5)
    local wasMod, wasShift, wasHandle = _G.IsModifiedClick, _G.IsShiftKeyDown, _G.HandleModifiedItemClick
    _G.IsModifiedClick = function(k) return k == nil or k == "CHATLINK" end
    _G.IsShiftKeyDown = function() return true end
    _G.HandleModifiedItemClick = function() return false end
    local thread
    for _, t in ipairs(shown(page(ns).recipe.stack, "spec")) do
        if t.name:GetText() == "Coarse Thread" then thread = t end
    end
    thread:Click()
    _G.IsModifiedClick, _G.IsShiftKeyDown, _G.HandleModifiedItemClick = wasMod, wasShift, wasHandle
    T.eq(page(ns).list.search:GetText(), "Coarse Thread", "the search took its name")
    T.eq(names(ns), "Brown Linen Shirt")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ChatFrameUtil.InsertLink: a Shift-clicked item goes into the profession search
-- while it has the focus.
T.test("craft game: Shift-click a bag item while the search has focus puts its name there", function()
    local ns = load()
    open(ns)
    local box = page(ns).list.search
    box:SetFocus()
    local was = _G.IsModifiedClick
    _G.IsModifiedClick = function(k) return k == nil or k == "CHATLINK" end
    HandleModifiedItemClick("|cffffffff|Hitem:4306::::::::|h[Silk Cloth]|h|r")
    _G.IsModifiedClick = was
    T.eq(box:GetText(), "Silk Cloth")
    T.eq(names(ns), "Bolt of Silk Cloth, Azure Silk Hood", "searched at once")
    box:ClearFocus()
    _G.IsModifiedClick = function(k) return k == nil or k == "CHATLINK" end
    HandleModifiedItemClick("|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r")
    _G.IsModifiedClick = was
    T.eq(box:GetText(), "Silk Cloth", "without the focus it stays")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- OPEN_RECIPE_RESPONSE (the tracker's click calls OpenRecipe): the window opens on
-- that recipe, waiting for a list still changing, from another profession too.
T.test("craft game: the tracker's click opens the window on that recipe", function()
    local ns = load({ tracked = { 101 } })
    DaylightUI.questsOwnTracker = true
    ns.Track.Fill()
    open(ns, 185)
    T.eq(ns.Window.Picked(), 2538)
    local h = ns.Track.holder
    h.heads[1]:GetScript("OnClick")(h.heads[1], "LeftButton")
    frame(30)
    T.eq(ns.Data.Profession().id, 197, "its profession")
    T.eq(ns.Window.Picked(), 101, "the recipe the tracker named")
    DaylightUI.questsOwnTracker = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- OnBlockHeaderClick: Shift links with a chat box open, Shift untracks without one,
-- right-click: View Recipe and Untrack.
T.test("craft game: the tracker takes Shift to link or untrack, and its menu views the recipe", function()
    local ns = load({ tracked = { 101, 102 } })
    DaylightUI.questsOwnTracker = true
    ns.Track.Fill()
    frame(5)
    local h = ns.Track.holder
    local inserted = {}
    local wasU, wasMod = _G.ChatFrameUtil, _G.IsModifiedClick
    _G.ChatFrameUtil = { GetActiveWindow = function() return {} end,
        InsertLink = function(l) inserted[#inserted + 1] = l; return true end }
    _G.IsModifiedClick = function(k) return k == nil or k == "CHATLINK" or k == "RECIPEWATCHTOGGLE" end
    h.heads[1]:GetScript("OnClick")(h.heads[1], "LeftButton")
    T.truthy(inserted[1] and inserted[1]:find("Henchant:101", 1, true), "linked: " .. tostring(inserted[1]))
    T.eq(#PW.Calls("OpenRecipe"), 0, "not opened")
    _G.ChatFrameUtil.GetActiveWindow = function() return nil end
    h.heads[1]:GetScript("OnClick")(h.heads[1], "LeftButton")
    T.eq(PW.Calls("SetRecipeTracked")[1] and PW.Calls("SetRecipeTracked")[1][2], false, "no chat box: untracked")
    _G.ChatFrameUtil, _G.IsModifiedClick = wasU, wasMod
    frame(5)
    local W = DaylightUI.Widgets
    h.heads[1]:GetScript("OnClick")(h.heads[1], "RightButton")
    local rows = {}
    for n = 1, 10 do local r = W.MenuRow(n); if r and r:IsVisible() then rows[#rows + 1] = r end end
    T.eq(#rows, 2, "View Recipe and Untrack")
    T.eq(rows[1].text:GetText(), PROFESSIONS_TRACKING_VIEW_RECIPE or "View Recipe")
    rows[1]:Click()
    T.eq(PW.Calls("OpenRecipe")[1] and PW.Calls("OpenRecipe")[1][1], 102)
    DaylightUI.questsOwnTracker = nil
    W.CloseMenu()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- PLAYER_TALENT_UPDATE: the game's recipe form reads again (a perk can change
-- what a recipe costs).
T.test("craft game: a talent change reads the list again", function()
    local ns = load()
    open(ns)
    T.eq(ns.List.lines[104].value:GetText(), "")
    PW.state.profs[1].recipes[4].free = true
    PW.state.bags[2589] = 4
    stub.FireEvent("PLAYER_TALENT_UPDATE")
    frame(5)
    T.eq(ns.List.lines[104].value:GetText(), "2", "re-read")
end)

-- The game's controller Y: a recipe offers Share too; a material offers See in bag,
-- Search the Auction House (while open) and Share.
T.test("craft game: on a controller, Y on a recipe can share it and Y on a material has its own menu", function()
    local ns = load()
    open(ns)
    local Pad = DaylightUI.Pad
    local wasOn = Pad.On
    Pad.On = function() return true end
    local W = DaylightUI.Widgets
    local function rowTexts()
        local out = {}
        for n = 1, 10 do local r = W.MenuRow(n); if r and r:IsVisible() then out[#out + 1] = r.text:GetText() end end
        return table.concat(out, ", ")
    end
    ns.List.Menu(ns.List.lines[101])
    T.truthy(rowTexts():find(SOCIAL_SHARE_TEXT or "Share", 1, true), rowTexts())
    W.CloseMenu()
    local tile = shown(page(ns).recipe.stack, "spec")[1]
    T.eq(type(tile.spec.onMenu), "function", "Y opens a material's menu")
    tile.spec.onMenu(tile)
    local all = rowTexts()
    T.falsy(all:find(CONTEXT_ACTION_LABEL_SEE_IN_BAG or "See in bag", 1, true), "no Daylight UI bags: " .. all)
    T.truthy(all:find(SOCIAL_SHARE_TEXT or "Share", 1, true), all)
    T.falsy(all:find(BUTTON_LAG_AUCTIONHOUSE or "Auction House", 1, true), "no AH open: " .. all)
    W.CloseMenu()
    Pad.On = wasOn
    ns.List.Menu(ns.List.lines[101])
    T.falsy(rowTexts():find(SOCIAL_SHARE_TEXT or "Share", 1, true), "a mouse keeps the game's menu: " .. rowTexts())
    W.CloseMenu()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- See in bag (the game's CONTEXT_ACTION_LABEL_SEE_IN_BAG): Daylight UI's bag opens
-- with the material's name in its search.
T.test("craft game: a material's See in bag opens the bag on it", function()
    stub.Load({ bags = true, before = function()
        PW.world({})()
        -- A backpack of 16, two items (the sweep's bag world).
        _G.Constants = _G.Constants or {}
        Constants.InventoryConstants = { NumBagSlots = 4, NumReagentBagSlots = 1 }
        local items = { [1] = { iconFileID = 101, stackCount = 5, quality = 3, hyperlink = "|Hitem:1|h" } }
        _G.C_Container = {
            GetContainerNumSlots = function(id) return id == 0 and 16 or 0 end,
            GetContainerItemInfo = function(bag, slot) return bag == 0 and items[slot] or nil end,
            GetContainerItemQuestInfo = function() return {} end,
            GetContainerNumFreeSlots = function(bag) return bag == 0 and 15 or 0, 0 end,
            HasContainerItem = function(bag, slot) return bag == 0 and items[slot] ~= nil end,
            SetItemSearch = function() end,
            SortBags = function() end,
            ContainerIDToInventoryID = function(id) return 30 + id end,
            GetContainerItemEquipmentSetInfo = function() return false, "" end,
        }
        _G.GetMoney = function() return 9592 end
    end })
    local ns = stub.craft
    frame(5)
    open(ns)
    local Pad = DaylightUI.Pad
    local wasOn = Pad.On
    Pad.On = function() return true end
    local W = DaylightUI.Widgets
    local tile = shown(page(ns).recipe.stack, "spec")[1]
    tile.spec.onMenu(tile)
    local see
    for n = 1, 10 do
        local r = W.MenuRow(n)
        if r and r:IsVisible() and r.text:GetText() == (CONTEXT_ACTION_LABEL_SEE_IN_BAG or "See in bag") then see = r end
    end
    T.truthy(see, "the bag is Daylight UI's: See in bag")
    see:Click()
    Pad.On = wasOn
    frame(5)
    local bag = stub.bags and stub.bags.window
    T.truthy(bag and bag:IsShown(), "the bag opened")
    T.eq(bag.search:GetText(), "Silk Cloth", "searched for the material")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
