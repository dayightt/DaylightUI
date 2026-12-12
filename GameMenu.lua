-- Adds a "DaylightUI" entry to the Escape menu that opens the options, and a
-- Cooldown Manager entry under it. Both go through the menu's own AddButton list,
-- so they match the other buttons even unskinned. The Skins module dresses the whole menu when it's on.
--
-- No protected calls: GameMenuFrame and its buttons aren't secure, and this
-- only reacts to the menu's OnShow without replacing the game's script. The
-- buttons hide the menu before opening anything, like the game's own do.

local _, DUI = ...
local L = DUI.L

-- The addon title's blue-to-orange gradient.
local LABEL = "|cff1e90ffD|r|cff4083f5a|r|cff6276e8y|r|cff8569d8l|r|cffa65dc3i|r"
    .. "|cffc556a3g|r|cffdc5881h|r|cffed685et|r|cfff8813cU|r|cffff9a1fI|r"

-- Paints text letter by letter along the title's gradient, so the Cooldown
-- Manager entry matches the Daylight UI one at any length or language.
local STOPS = {}
for hex in LABEL:gmatch("|cff(%x%x%x%x%x%x)") do
    STOPS[#STOPS + 1] = { tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16) }
end

local function inGradient(text)
    local chars = {}
    for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
    local letters = 0
    for _, ch in ipairs(chars) do if ch ~= " " then letters = letters + 1 end end
    local out, n = {}, 0
    for _, ch in ipairs(chars) do
        if ch == " " then
            out[#out + 1] = ch
        else
            local t = letters > 1 and n / (letters - 1) or 0
            local pos = 1 + t * (#STOPS - 1)
            local i = math.min(math.floor(pos), #STOPS - 1)
            local f, a, b = pos - i, STOPS[i], STOPS[i + 1]
            local function mix(k) return math.floor(a[k] + (b[k] - a[k]) * f + 0.5) end
            out[#out + 1] = string.format("|cff%02x%02x%02x%s|r", mix(1), mix(2), mix(3), ch)
            n = n + 1
        end
    end
    return table.concat(out)
end

-- The Cooldown Manager button does what /cdm does: Daylight UI's layout editor
-- when its Cooldown Manager is on (the Action Bars module sets
-- DUI.OpenCooldownManager and returns true when it took the click), otherwise the
-- game's own settings window, opened the way the game's /cdm opens it.
local function openCooldowns()
    local open = DUI.OpenCooldownManager
    if type(open) == "function" and open() then return end
    local settings = _G.CooldownViewerSettings
    if type(settings) == "table" and type(settings.ShowUIPanel) == "function" then settings:ShowUIPanel(false) end
end

-- Never through HideUIPanel: from addon code it leaves the game's panel manager
-- tainted (Win.HideGame).
local function closeMenu() DUI.Win.HideGame(GameMenuFrame) end

-- Grayed out with the game's own reason when the client says the Cooldown Manager
-- isn't available yet, as its Edit Mode does.
local function cooldownsAvailable()
    local C = _G.C_CooldownViewer
    if type(C) ~= "table" or type(C.IsCooldownViewerAvailable) ~= "function" then return true end
    local ok, why = C.IsCooldownViewerAvailable()
    if ok == false then return false, why end
    return true
end

local function hasCooldowns()
    return type(DUI.OpenCooldownManager) == "function" or type(_G.CooldownViewerSettings) == "table"
end

-- Skins dresses the menu (its "Menus, loot and items" pack, which needs a
-- reload to switch) with room for a second line. Without it, the game's
-- buttons are one line tall.
local function menuSkinned()
    local m = DUI:GetModule("Skins")
    return type(m) == "table" and m.enabled == true and DUI:Get("Skins", "packs.system") ~= false
end

-- The game's labels are short, and its menu buttons draw them in its large font
-- with no width of their own, so a longer one (the Cooldown Manager entry, or
-- either in another language) ran past the button's ends. Held inside them, it
-- wraps onto a second line instead. The pool hands the same buttons out again;
-- a label that fits looks the same with the limit left on.
-- On the unskinned buttons a second line spills over the top and bottom, so
-- there the label stays on one line, drawn smaller when it's too wide.
local LABEL_INSET = 16
local LABEL_MIN_SCALE = 0.7

-- Those labels get their wrap and full size back before the menu is rebuilt,
-- as the pool may hand their buttons to the game's own entries.
local oneLine = setmetatable({}, { __mode = "k" })
local function restoreLabels()
    for fs, wrap in pairs(oneLine) do
        fs:SetWordWrap(wrap)
        if type(fs.SetTextScale) == "function" then fs:SetTextScale(1) end
        oneLine[fs] = nil
    end
end

local function fitLabel(btn, single)
    if type(btn) ~= "table" or type(btn.GetFontString) ~= "function" then return end
    local fs = btn:GetFontString()
    local w = btn:GetWidth()
    if type(fs) ~= "table" or type(w) ~= "number" or w <= LABEL_INSET * 2 then return end
    local room = w - LABEL_INSET * 2
    fs:SetWidth(room)
    if not single then return end
    oneLine[fs] = fs:CanWordWrap()
    fs:SetWordWrap(false)
    if type(fs.SetTextScale) ~= "function" then return end
    local wide = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    if type(wide) ~= "number" then wide = fs:GetStringWidth() end
    if type(wide) == "number" and not DUI.IsSecret(wide) and wide > room then
        fs:SetTextScale(math.max(LABEL_MIN_SCALE, room / wide))
    end
end

-- The menu builds its buttons from a list (InitButtons/AddButton) with gaps
-- between sections. Daylight UI's goes right above AddOns, taking the gap above it so
-- it heads that section, and the menu lays itself out to fit.
local function addToMenu(menu)
    restoreLabels()
    local single = not menuSkinned()
    local b = menu:AddButton(LABEL, function()
        closeMenu()
        DUI.OptionsPanel.Show()
    end)
    local cd
    if hasCooldowns() then
        local ok, why = cooldownsAvailable()
        -- The short name fits the unskinned buttons at full size in English.
        local name = single and L["Cooldowns"] or L["Cooldown Manager"]
        cd = menu:AddButton(inGradient("DUI " .. name), function()
            closeMenu()
            openCooldowns()
        end, not ok, why)
    end
    fitLabel(b, single)
    fitLabel(cd, single)
    if type(b) ~= "table" or type(menu.buttonPool) ~= "table" then return end
    for other in menu.buttonPool:EnumerateActive() do
        if other ~= b and other ~= cd and other:GetText() == ADDONS and type(other.layoutIndex) == "number" then
            b.layoutIndex = other.layoutIndex - 0.5
            b.topPadding, other.topPadding = other.topPadding, nil
            if type(cd) == "table" then cd.layoutIndex, cd.topPadding = other.layoutIndex - 0.25, nil end
        end
    end
    if menu.MarkDirty then menu:MarkDirty() end
end

DUI.RegisterEvent("PLAYER_LOGIN", function()
    if type(GameMenuFrame) ~= "table" then return end
    if type(rawget(GameMenuFrame, "AddButton")) ~= "function" then return end
    -- The game rebuilds the list (InitButtons) only from the menu's OnShow and
    -- OnEvent, so re-add the button after each without hooking the menu's methods.
    local function after(menu) DUI.SafeCall(addToMenu, menu) end
    GameMenuFrame:HookScript("OnShow", after)
    GameMenuFrame:HookScript("OnEvent", after)
end)
