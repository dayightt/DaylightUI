-- On retail a new profile opens the game's own windows where Daylight UI's are
-- shaped for WoW: Forever (professions, guild,
-- inspect, social, quest log, auction house). The swap button on each still
-- brings Daylight UI's. Forever keeps Daylight UI's windows by default.
local stub = require("stub")

local WINDOWS = {
    { "Professions", "enabled" }, { "Guild", "enabled" },
    { "Inspect", "enabled" }, { "Social", "enabled" }, { "Quests", "journal" }, { "AuctionHouse", "enabled" },
}
-- These fit both games and stay Daylight UI's on retail too.
local KEPT = { { "Book", "enabled" }, { "Character", "enabled" }, { "NPC", "enabled" }, { "Mailbox", "enabled" } }

local function login(game)
    local DUI = stub.Load({ game = game, quests = true, auctionhouse = true })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    return DUI
end

T.test("retail: a new profile opens the game's professions, guild, inspect, social, quest log and auction house, and Daylight UI's spellbook", function()
    local DUI = login("retail")
    for _, w in ipairs(WINDOWS) do
        T.eq(DUI:Get(w[1], w[2]), false, w[1] .. "." .. w[2])
    end
    for _, w in ipairs(KEPT) do T.eq(DUI:Get(w[1], w[2]), true, w[1]) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail: picking Daylight UI's window is kept, and picking the game's again saves nothing", function()
    local DUI = login("retail")
    DUI:Set("Inspect", "enabled", true); stub.RunTimers()
    T.eq(DUI:Get("Inspect", "enabled"), true)
    DUI:Set("Inspect", "enabled", false); stub.RunTimers()
    T.eq(DUI:Get("Inspect", "enabled"), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever: Daylight UI's windows stay the default", function()
    local DUI = login("forever")
    for _, w in ipairs(WINDOWS) do T.eq(DUI:Get(w[1], w[2]), true, w[1] .. "." .. w[2]) end
    for _, w in ipairs(KEPT) do T.eq(DUI:Get(w[1], w[2]), true, w[1]) end
end)

-- The skins of retail's own windows (DaylightUI_Skins/Packs/Retail.lua).
local function skins(game, before)
    stub.Load({ game = game, skins = true, before = before })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    return stub.skins
end

local function tex(parent, key, art, file)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    if file then t:SetTexture(art) else t:SetAtlas(art) end
    if key then parent[key] = t end
    return t
end

-- Every script put on a frame after it was built, by frame.
local function spy(f, seen)
    local was = f.HookScript
    f.HookScript = function(self, what, fn)
        seen[#seen + 1] = what
        return was(self, what, fn)
    end
    return f
end

local function show(SK, f)
    f:Hide(); f:Show(); stub.RunTimers()
    for _ = 1, 10 do stub.RunOnUpdate(SK.Kit.walker, 0.02) end
    stub.RunTimers()
end

T.test("retail skins: a window loses its frame art and keeps its pictures, a thin line turns gray", function()
    local f, wood, art, line, inner
    local SK = skins("retail", function()
        f = CreateFrame("Frame", "HelpFrame", UIParent); f:SetSize(600, 400); f:Hide()
        local page = CreateFrame("Frame", nil, f)
        f.Page = page
        wood = tex(page, nil, "housing-wood-frame")
        inner = tex(page, nil, "Interface\\Common\\Moneyframe", true)
        art = tex(page, nil, "delves-companion-background")
        line = tex(page, nil, "Options_HorizontalDivider")
    end)
    show(SK, f)
    T.truthy(SK.Kit.ShellOf(f), "Daylight UI's frame around it")
    T.eq(wood:GetAlpha(), 0, "the wood is gone")
    T.eq(inner:GetAlpha(), 0, "art drawn from a file too")
    T.eq(art:GetAlpha(), 1, "a picture stays")
    T.eq(line:GetAlpha(), 1, "a divider stays")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail skins: no show, press or enable script on anything inside a game window", function()
    local f, seen, button, check, page = nil, {}, nil, nil, nil
    local SK = skins("retail", function()
        f = CreateFrame("Frame", "HelpFrame", UIParent); f:SetSize(600, 400); f:Hide()
        page = spy(CreateFrame("Frame", nil, f), seen)
        button = spy(CreateFrame("Button", nil, page), seen)
        button:SetSize(120, 22)
        for _, key in ipairs({ "Left", "Middle", "Right" }) do tex(button, key, "x", true) end
        local fs = button:CreateFontString(nil, "ARTWORK"); fs:SetText("Go"); button.Text = fs
        check = spy(CreateFrame("CheckButton", nil, page), seen)
        check:SetSize(24, 24)
        check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end)
    show(SK, f)
    T.truthy(SK.Kit.ButtonOf(button), "the button is dressed")
    for _, what in ipairs(seen) do
        T.truthy(what == "OnEnter" or what == "OnLeave" or what == "PostClick", "a script on " .. what)
    end
end)

T.test("retail skins: a page is dressed when it comes into view, a frame after the game shows it", function()
    local f, page
    local SK = skins("retail", function()
        f = CreateFrame("Frame", "HelpFrame", UIParent); f:SetSize(600, 400); f:Hide()
        page = CreateFrame("Frame", nil, f)
        CreateFrame("Frame", nil, page)
        page:Hide()
    end)
    show(SK, f)
    local late = tex(page, nil, "housing-wood-frame")   -- the game builds it when the page opens
    page:Show()
    stub.RunOnUpdate(SK.Kit.quietPoller, 0.02); stub.RunTimers()
    for _ = 1, 5 do stub.RunOnUpdate(SK.Kit.walker, 0.02) end
    T.eq(late:GetAlpha(), 0, "dressed with the page")
end)

T.test("retail skins: applicants, search results, widgets and the currency transfer stay the game's", function()
    local kept = {}
    local SK = skins("retail", function()
        local pve = CreateFrame("Frame", "PVEFrame", UIParent); pve:SetSize(560, 430); pve:Hide()
        local lfg = CreateFrame("Frame", "LFGListFrame", pve)
        lfg.ApplicationViewer = CreateFrame("Frame", nil, lfg)
        lfg.SearchPanel = CreateFrame("Frame", nil, lfg)
        lfg.SearchPanel.ScrollBox = CreateFrame("Frame", nil, lfg.SearchPanel)
        local widgets = CreateFrame("Frame", nil, pve)
        widgets.RegisterForWidgetSet = function() end
        local popup = CreateFrame("Frame", "TokenFramePopup", UIParent); popup:SetSize(200, 200); popup:Hide()
        popup.CurrencyTransferToggleButton = CreateFrame("Button", nil, popup)
        for i, host in ipairs({ lfg.ApplicationViewer, lfg.SearchPanel.ScrollBox, widgets, popup.CurrencyTransferToggleButton }) do
            kept[i] = tex(host, nil, "housing-wood-frame")
            kept[i + 4] = tex(CreateFrame("Frame", nil, host), nil, "housing-wood-frame")
        end
    end)
    stub.FireEvent("ADDON_LOADED", "Blizzard_TokenUI")
    show(SK, PVEFrame); show(SK, TokenFramePopup)
    T.truthy(SK.Kit.ShellOf(PVEFrame), "the window itself is dressed")
    for i, t in ipairs(kept) do T.eq(t:GetAlpha(), 1, "left alone: " .. i) end
    for _, name in ipairs(SK.WindowMove.WINDOWS) do
        T.truthy(name ~= "PVEFrame" and name ~= "SettingsPanel", name .. " is never moved")
    end
end)

T.test("retail skins: the picked button on the left lights up, read from the picture it draws", function()
    local f, a, b
    local SK = skins("retail", function()
        f = CreateFrame("Frame", "PVEFrame", UIParent); f:SetSize(560, 430); f:Hide()
        local function make()
            local x = CreateFrame("Button", nil, f)
            x:SetSize(224, 80)
            tex(x, "bg", "Interface\\Common\\bluemenu-main", true)
            tex(x, "icon", "Interface\\Icons\\x", true)
            tex(x, "ring", "Interface\\Common\\bluemenu-ring", true)
            -- The client answers with all four corners, whatever it was given.
            x.bg.SetTexCoord = function(self, l, r, t, b) self.at = { l, t, l, b, r, t, r, b } end
            x.bg.GetTexCoord = function(self) return unpack(self.at) end
            x.bg:SetTexCoord(0.004, 0.878, 0.752, 0.830)
            return x
        end
        a, b = make(), make()
    end)
    show(SK, f)
    local Kit = SK.Kit
    T.eq(a.bg:GetAlpha(), 0, "the game's button picture is gone")
    T.eq(a.icon:GetAlpha(), 1, "its icon stays")
    a.bg:SetTexCoord(0.004, 0.878, 0.672, 0.750)   -- grayed out
    b.bg:SetTexCoord(0.004, 0.878, 0.592, 0.670)   -- GroupFinderFrame_SelectGroupButton
    stub.RunOnUpdate(Kit.quietPoller, 0.02)
    T.truthy(Kit.RowOf(b).picked, "picked")
    T.falsy(Kit.RowOf(a).picked, "the other isn't")
end)

T.test("retail skins: every window has a switch, and one switched off stays the game's", function()
    local f
    local SK = skins("retail", function()
        _G.DaylightUIDB = { modules = { Skins = { windows = { help = false } } } }
        f = CreateFrame("Frame", "HelpFrame", UIParent); f:SetSize(600, 400); f:Hide()
    end)
    show(SK, f)
    T.isnil(SK.Kit.ShellOf(f))
    local rows = {}
    for _, g in ipairs(DaylightUI.Options.GetPage("Skins.skins").groups) do
        for _, item in ipairs(g.items) do if item.key then rows[item.key] = true end end
    end
    local n = 0
    for _, def in ipairs(SK.Engine.skins) do
        if def.pack == "retail" then
            n = n + 1
            T.truthy(rows["windows." .. tostring(SK.SWITCH_OF[def.key])], def.key .. " has a switch on the page")
        end
    end
    T.truthy(n > 130, "every window: " .. n)
end)

T.test("forever: none of retail's skins, switches or rules", function()
    local SK = skins("forever")
    for _, def in ipairs(SK.Engine.skins) do T.truthy(def.pack ~= "retail", def.key) end
    for _, s in ipairs(SK.SWITCHES) do T.truthy(s.key ~= "housing" and s.key ~= "pve", s.key) end
    T.isnil(SK.Engine.WalkOpts)
    T.isnil(SK.Engine.DRAG)
end)
