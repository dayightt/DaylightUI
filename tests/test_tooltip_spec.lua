local stub = require("stub")
local BW = require("bookworld")
local IW = require("inspectworld")

-- A player's talent spec on their tooltip on Forever (Specs.lua): the game is
-- asked to inspect whoever the mouse rests on, and the tree with the most
-- points names the spec.

local post, clock = {}, 0

local function lined(tip)
    local name = tip:GetName()
    tip.__n = 0
    local function line(side, i)
        local key = name .. "Text" .. side .. i
        _G[key] = _G[key] or tip:CreateFontString(key)
        return _G[key]
    end
    function tip:NumLines() return self.__n end
    function tip:ClearLines()
        for i = 1, self.__n do line("Left", i):SetText(nil); line("Right", i):SetText(nil) end
        self.__n = 0
    end
    function tip:AddDoubleLine(l, r, lr, lg, lb, rr, rg, rb)
        self.__n = self.__n + 1
        local left, right = line("Left", self.__n), line("Right", self.__n)
        left:SetText(l); left:SetTextColor(lr or 1, lg or 1, lb or 1)
        right:SetText(r); right:SetTextColor(rr or 1, rg or 1, rb or 1)
    end
    function tip:AddLine(t, r, g, b) self:AddDoubleLine(t, nil, r, g, b) end
    function tip:SetOwner(owner, anchor)
        self.__owner, self.__anchor = owner, anchor
        self:ClearLines()
        local cleared = self:GetScript("OnTooltipCleared")
        if cleared then cleared(self) end
    end
    function tip:GetOwner() return self.__owner end
    function tip:GetAnchorType() return self.__anchor end
    stub.TooltipSizes(tip)
    return tip
end

local function tooltips()
    post = {}
    Enum.TooltipDataType = { Item = 0, Spell = 1, Unit = 2 }
    _G.TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function(kind, fn)
        post[kind] = post[kind] or {}
        table.insert(post[kind], fn)
    end }
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    tip.NineSlice = CreateFrame("Frame", nil, tip)
    lined(tip)
    function tip:GetUnit() return nil, self.__unit end
    function tip:GetItem() end
    tip:SetScript("OnShow", function(self) self:ClearPadding() end)
    tip:Hide()
    tip.shoppingTooltips = { lined(stub.CompareTooltip("ShoppingTooltip1")), lined(stub.CompareTooltip("ShoppingTooltip2")) }
    CreateFrame("StatusBar", "GameTooltipStatusBar", tip)
end

-- Points in the three warrior trees, on nodes of the fake tree.
local function tree(arms, fury, prot)
    local left = { [BW.ARMS] = arms, [BW.FURY] = fury, [BW.PROT] = prot }
    local nodes = BW.WarriorNodes()
    for _, n in ipairs(nodes) do
        n.rank = nil
        if (left[n.group] or 0) > 0 then n.rank, n.max, left[n.group] = left[n.group], left[n.group], 0 end
    end
    return BW.NewTree({ nodes = nodes })
end

local CLASS = { WARRIOR = "Warrior", DRUID = "Druid", MAGE = "Mage" }

-- opts: style, saved (the Tooltip module's saved settings), trees = the points.
local function login(opts)
    opts = opts or {}
    local setup = IW.world({ itemLevel = { mouseover = 58 } })
    stub.Load({ tooltip = true, before = function()
        setup()
        tooltips()
        _G.DaylightUIDB = opts.db
        stub.units.mouseover = { name = "Korgan", class = "WARRIOR", isPlayer = true, level = 60, guid = "Player-7", race = "Orc" }
        BW.trees[IW.CONFIG] = tree(unpack(opts.points or { 5, 46, 0 }))
        C_Traits.HasValidInspectData = function() return true end
        local class = _G.UnitClass
        _G.UnitClass = function(u)
            local _, token, id = class(u)
            if token then return CLASS[token] or token, token, id end
        end
    end })
    clock = 1000
    _G.GetTime = function() return clock end
    DaylightUI:Set("Tooltip", "style", opts.style or "rich")
    stub.RunTimers()
end

local function hover(unit, lines)
    unit = unit or "mouseover"
    local tip = GameTooltip
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    tip.__unit = unit
    local data = { type = 2, lines = {} }
    for i, t in ipairs(lines or { "Korgan", "Dawnwatch", "Level 60 Orc Warrior" }) do tip:AddLine(t); data.lines[i] = {} end
    for _, fn in ipairs(post.ALL or {}) do fn(tip, data) end
    for _, fn in ipairs(post[2] or {}) do fn(tip, data) end
    tip:Show()
    tip:GetScript("OnUpdate")(tip, 0.02)
end

local function wait(s) clock = clock + s; stub.RunTimers() end
local function asked() return #IW.Calls("NotifyInspect") end
local function answer(guid)
    stub.FireEvent("INSPECT_READY", guid or "Player-7")
    if GameTooltip:IsShown() then GameTooltip:GetScript("OnUpdate")(GameTooltip, 0.02) end
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function strip(s) return s and (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- The card's first tag, and its rows as { label = value }.
local function card()
    local p = stub.tooltip.RichPanel.Get(GameTooltip)
    local rows, order = {}, {}
    for i = 1, p.count do
        local it = p.items[i]
        if it.kind == "row" then
            local label = stub.Text(it.label)
            rows[label] = strip(stub.Text(it.value))
            order[#order + 1] = label
        end
    end
    return stub.Text(p.items[1].tags[1].text), rows, order
end
local function plainLines()
    local out = {}
    for i = 1, GameTooltip:NumLines() do
        out[i] = strip((_G["GameTooltipTextLeft" .. i]:GetText() or "") .. "|r" .. (_G["GameTooltipTextRight" .. i]:GetText() or ""))
    end
    return out
end
local function has(want)
    for _, t in ipairs(plainLines()) do if t == want then return true end end
    return false
end

T.test("tooltip spec: resting on a player asks once, and the answer names the spec on the card", function()
    login()
    hover()
    T.eq((card()), "WARRIOR", "today's card until the answer")
    T.eq(asked(), 0, "never straight from the hover")
    wait(1)
    T.eq(asked(), 1)
    answer()
    local tag, rows, order = card()
    T.eq(tag, "FURY WARRIOR")
    T.eq(rows.Talents, "5 / 46 / 0")
    T.eq(rows["Item level"], "58")
    T.eq(order[#order], "Talents", "the last row, over the bars")
    -- Again: remembered, nothing asked.
    GameTooltip:Hide()
    wait(5)
    hover()
    T.eq((card()), "FURY WARRIOR", "there at once")
    wait(5)
    T.eq(asked(), 1)
    clean()
end)

T.test("tooltip spec: most points wins, an even split names none but shows the points", function()
    login({ points = { 20, 20, 11 } })
    hover(); wait(1); answer()
    local tag, rows = card()
    T.eq(tag, "WARRIOR")
    T.eq(rows.Talents, "20 / 20 / 11")
    login({ points = { 0, 0, 0 } })
    hover(); wait(1); answer()
    tag, rows = card()
    T.eq(tag, "WARRIOR")
    T.isnil(rows.Talents, "no points, no row")
    wait(10)
    T.eq(asked(), 1, "and not asked again")
    clean()
end)

for _, style in ipairs({ "simple", "verysimple" }) do
    T.test("tooltip spec: " .. style .. " names it in the class line, the points last", function()
        login({ style = style })
        hover()
        T.truthy(has("Level 60 Orc Warrior"))
        wait(1); answer()
        T.truthy(has("Level 60 Orc Fury Warrior"), table.concat(plainLines(), " / "))
        local n = GameTooltip:NumLines()
        T.eq(plainLines()[n], "Talents:5 / 46 / 0")
        answer()
        T.eq(GameTooltip:NumLines(), n, "a second answer adds nothing")
        hover()
        T.truthy(has("Level 60 Orc Fury Warrior"), "remembered")
        -- The class on a line of its own, and a guild with the class in its name.
        hover(nil, { "Korgan", "Warriors of Dawn", "Level 60 Orc (Player)", "Warrior" })
        T.truthy(has("Warriors of Dawn"), "the guild is left alone")
        T.truthy(has("Fury Warrior"))
        -- No class anywhere: the spec sits by the points.
        hover(nil, { "Korgan", "Level 60 Orc (Player)" })
        T.truthy(has("Talents:Fury 5 / 46 / 0"), table.concat(plainLines(), " / "))
        clean()
    end)
end

-- Where a line's words are in the class color: the whole line, or the words
-- between the color code and its end.
local function painted(i)
    T.truthy(DaylightUI.Style.RawClassColor("WARRIOR"), "the class has a color")
    local fs = _G["GameTooltipTextLeft" .. i]
    local r, g, b = DaylightUI.Style.ClassTextColor("WARRIOR")
    local lr, lg, lb = fs:GetTextColor()
    if lr == r and lg == g and lb == b then return fs:GetText() end
    local code = DaylightUI.Win.Parts.Hex({ r, g, b })
    local from = fs:GetText():find(code, 1, true)
    return from and fs:GetText():sub(from + #code):match("^(.-)|r") or nil
end

for _, style in ipairs({ "simple", "verysimple" }) do
    T.test("tooltip spec: " .. style .. " has the class and spec in the class color", function()
        login({ style = style })
        RAID_CLASS_COLORS.WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }
        hover()
        T.eq(painted(3), "Warrior", "only the class in the level line")
        T.isnil(painted(2), "not the guild")
        wait(1); answer()
        T.eq(painted(3), "Fury Warrior", "the spec too when it lands")
        hover()
        T.eq(painted(3), "Fury Warrior", "and when it's remembered")
        stub.units.mouseover.guild = "Warrior"
        hover(nil, { "Korgan", "Warrior", "Level 60 Orc (Player)", "Warrior" })
        T.isnil(painted(2), "a guild named like the class")
        T.eq(painted(4), "Fury Warrior", "a line of its own")
        DaylightUI:Set("Tooltip", "classColors", false)
        stub.RunTimers()
        hover()
        T.isnil(painted(3), "off with class-colored names")
        clean()
    end)

    T.test("retail tooltip: " .. style .. " has the spec and class line in the class color", function()
        stub.Load({ game = "retail", tooltip = true, before = function()
            tooltips()
            require("retailworld").Player({ class = "PALADIN", spec = 3 })
            local class = _G.UnitClass
            _G.UnitClass = function(u)
                local _, token, id = class(u)
                if token then return CLASS[token] or token, token, id end
            end
        end })
        DaylightUI:Set("Tooltip", "style", style)
        stub.RunTimers()
        RAID_CLASS_COLORS.WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }
        stub.units.mouseover = { name = "Garrosh", class = "WARRIOR", isPlayer = true, level = 80, guid = "Player-7", guild = "Fury Warrior" }
        hover(nil, { "Garrosh", "Fury Warrior", "Level 80 Orc (Player)", "Fury Warrior", "Horde", "Main: Fury Warrior" })
        T.eq(painted(4), "Fury Warrior")
        for _, i in ipairs({ 2, 3, 5, 6 }) do T.isnil(painted(i), "line " .. i) end
        stub.units.mouseover.guild = nil
        hover(nil, { "Garrosh", "Level 5 Orc (Player)", "Warrior", "Horde" })
        T.eq(painted(3), "Warrior", "no spec yet")
        -- In a fight the game hides the words: nothing is read, no error.
        hover(nil, { "Garrosh", "Level 80 Orc (Player)", stub.Secret and stub.Secret("Fury Warrior") or "x", "Horde" })
        clean()
    end)
end

T.test("tooltip spec: sweeping over a crowd asks about the one the mouse rests on", function()
    login()
    for i = 1, 20 do
        stub.units["raid" .. i] = { name = "P" .. i, class = "WARRIOR", isPlayer = true, level = 60, guid = "Player-R" .. i }
        hover("raid" .. i)
        wait(0.1)
    end
    T.eq(asked(), 0)
    wait(1)
    T.eq(asked(), 1)
    T.eq(IW.Calls("NotifyInspect")[1][1], "raid20")
    clean()
end)

T.test("tooltip spec: a lost answer is asked for again, a few times and no more", function()
    login()
    hover()
    for _ = 1, 40 do wait(1) end
    T.eq(asked(), DaylightUI.Specs.TRIES)
    clean()
end)

T.test("tooltip spec: never while the player is inspecting someone", function()
    login()
    IW.Inspect("target")
    stub.RunTimers()
    T.truthy(InspectFrame:IsShown())
    local before = asked()
    hover()
    for _ = 1, 10 do wait(1) end
    T.eq(asked(), before, "their inspect is left alone")
    IW.Hide()
    for _ = 1, 4 do wait(1) end
    T.eq(asked(), before + 1, "asked once it closes")
    clean()
end)

T.test("tooltip spec: an inspect someone else asked for is kept too, for the right player", function()
    login()
    stub.units.party1 = { name = "Bo", class = "WARRIOR", isPlayer = true, level = 60, guid = "Player-8" }
    NotifyInspect("party1")
    local before = asked()
    -- An old answer, for someone other than the last one asked about, isn't theirs.
    stub.FireEvent("INSPECT_READY", "Player-7")
    T.isnil(stub.tooltip.TipSpecs.Of("mouseover"))
    stub.FireEvent("INSPECT_READY", "Player-8")
    hover("party1", { "Bo", "Level 60 Orc Warrior" })
    T.eq((card()), "FURY WARRIOR")
    wait(3)
    T.eq(asked(), before)
    clean()
end)

T.test("tooltip spec: a fight asks nothing, but still shows what's known", function()
    login()
    hover()
    stub.EnterCombat()
    for _ = 1, 5 do wait(1) end
    T.eq(asked(), 0, "the fight began during the wait")
    stub.LeaveCombat()
    hover(); wait(1); answer()
    T.eq(asked(), 1)
    stub.EnterCombat()
    hover()
    T.eq((card()), "FURY WARRIOR")
    stub.LeaveCombat()
    clean()
end)

T.test("tooltip spec: a hidden player is never asked about", function()
    login()
    local guid = _G.UnitGUID
    _G.UnitGUID = function(u) return stub.Secret(guid(u) or "x") end
    hover()
    for _ = 1, 5 do wait(1) end
    T.eq(asked(), 0)
    stub.FireEvent("INSPECT_READY", stub.Secret("Player-7"))
    _G.UnitGUID = guid
    clean()
end)

T.test("tooltip spec: your own is read with no inspect", function()
    login()
    BW.trees[DaylightUI.Book.TalentData.ConfigID()] = tree(31, 20, 0)
    stub.units.player.class, stub.units.player.level = "WARRIOR", 60
    hover("player", { "Me", "Level 60 Orc Warrior" })
    T.eq((card()), "ARMS WARRIOR")
    wait(3)
    T.eq(asked(), 0)
    clean()
end)

T.test("tooltip spec: Feral Combat reads as Feral Druid, a rogue's Combat stays", function()
    login()
    local S = stub.tooltip.TipSpecs
    T.eq(S.Words("Feral Combat", "Druid"), "Feral Druid")
    T.eq(S.Words("Elemental Combat", "Shaman"), "Elemental Shaman")
    T.eq(S.Words("Combat", "Rogue"), "Combat Rogue")
end)

T.test("tooltip spec: switched off, nothing is asked and tooltips are as before", function()
    login()
    DaylightUI:Set("Tooltip", "showSpec", false)
    stub.RunTimers()
    hover()
    for _ = 1, 5 do wait(1) end
    T.eq(asked(), 0)
    answer()
    T.eq((card()), "WARRIOR")
    clean()
end)

-- ---------------------------------------------------------------------
-- Players from before it
-- ---------------------------------------------------------------------

local function old() return { version = 2, profileData = { ["DPS/Tank"] = { modules = { Tooltip = { textSize = 13 } } } } } end

T.test("tooltip spec: a profile from before keeps its tooltips, and is asked once at login", function()
    login({ db = old() })
    T.eq(DaylightUI:Get("Tooltip", "showSpec"), false)
    hover(); wait(1)
    T.eq(asked(), 0)
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
    T.truthy(stub.AskText():find("spec", 1, true), "asked: " .. stub.AskText())
    DaylightUI.Widgets.CloseAsk()
    T.eq(DaylightUI:Get("Tooltip", "showSpec"), false, "closing it changes nothing")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    stub.RunTimers()
    T.eq(stub.AskText(), "", "never asked twice")
    DaylightUI.DB.Init()
    T.eq(DaylightUI:Get("Tooltip", "showSpec"), false)
    clean()
end)

T.test("tooltip spec: yes turns it on at once, and it stays on", function()
    login({ db = old() })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
    DaylightUI.Widgets.Answer(true)
    T.eq(DaylightUI:Get("Tooltip", "showSpec"), true)
    stub.RunTimers()
    hover(); wait(1)
    T.eq(asked(), 1)
    DaylightUI.DB.Init()
    T.eq(DaylightUI:Get("Tooltip", "showSpec"), true, "the step runs once")
    clean()
end)

T.test("tooltip spec: a new profile has it on and is never asked", function()
    login()
    T.eq(DaylightUI:Get("Tooltip", "showSpec"), true)
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
    T.falsy(stub.AskText():find("spec", 1, true))
    DaylightUI.Profiles.Create("Fresh", { general = {}, modules = {}, positions = {} })
    local fresh = DaylightUIDB.profileData.Fresh.modules.Tooltip or {}
    T.truthy(fresh.showSpec ~= false and not fresh.specAsk, "nor is one made later")
    -- And it stays on at the next login.
    DaylightUI.DB.Active().unsaved = nil
    stub.FireEvent("PLAYER_LOGOUT")
    login({ db = DaylightUIDB })
    T.eq(DaylightUI:Get("Tooltip", "showSpec"), true)
end)

T.test("tooltip spec: a player from 3.1 sees nothing change", function()
    local Check = require("release_check")
    T.eq(Check.Load(Check.From31("forever")):Get("Tooltip", "showSpec"), false)
end)

T.test("tooltip spec: the question never comes up in a battleground or dungeon, but once you're out", function()
    login({ db = old() })
    for _, kind in ipairs({ "pvp", "party", "raid" }) do
        stub.SetInstance(kind)
        stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
        stub.RunTimers()
        T.eq(stub.AskText(), "", kind)
        T.eq(DaylightUI:Get("Tooltip", "specAsk"), true, "still to be asked")
    end
    -- Entered in the seconds before it would have come up.
    stub.SetInstance("none")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.SetInstance("pvp")
    stub.RunTimers()
    T.eq(stub.AskText(), "")
    stub.SetInstance("none")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.RunTimers()
    T.truthy(stub.AskText():find("spec", 1, true), "asked back in the open world")
    clean()
end)
