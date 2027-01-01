-- Namespace, output, client events, internal callbacks, the after-combat
-- queue and the /dui command. The module registry and settings access are
-- further down.

local ADDON_NAME, DUI = ...
local L = DUI.L -- Locales/Locales.lua, loaded first
_G.DaylightUI = DUI

DUI.ADDON_NAME = ADDON_NAME

-- Which game this is, read once from the client's interface number: retail is
-- 12xxxx, WoW: Forever 16xxx. Anything else counts as Forever, the game Daylight UI
-- is built for. Everything that differs on retail asks DUI.IS_RETAIL.
do
    local toc = type(GetBuildInfo) == "function" and select(4, GetBuildInfo()) or nil
    DUI.IS_RETAIL = type(toc) == "number" and toc >= 120000
    DUI.IS_FOREVER = not DUI.IS_RETAIL
end
-- A default that differs by game: DUI.ForGame(onForever, onRetail).
function DUI.ForGame(forever, retail)
    if DUI.IS_RETAIL then return retail end
    return forever
end

-- What the core files define. If one is missing at login (an update caught
-- halfway) a single line is printed. tests/test_guards.lua keeps this in sync.
DUI.CORE_PARTS = { "DB", "Pixel", "Style", "ShellGlow", "Palette", "Gilt", "Tips", "ItemStats", "GameFonts", "DamageText", "Motion", "Sound", "Pad", "PadInvite", "Media", "Health", "Weapons", "Threat", "Specs", "Interrupt", "CastTarget", "Defensives", "ResourceKinds", "Dodges", "Spots", "Dots", "PrivateAuras", "Taint", "Watchdog", "BugReport", "PlateReport", "Gradients", "BarFx", "Movers",
    "GameMovers", "PTRButton", "QuestieAside", "PrettyAside", "OpenMap", "CombatText", "BossTimeline", "BossWarnings", "Fade", "FadeUpgrade", "EditMode", "Options", "OptionsTheme", "Widgets", "SampleStrip",
    "OptionsNav", "OptionsResults", "OptionsPanel", "OptionsHome", "Installer", "InstallerDraft", "InstallerPages", "InstallerCards", "InstallerScreen",
    "InstallerUI", "InstallerChrome", "InstallerSteps", "InstallerPlugins", "InstallerLooks", "InstallerDuel", "Welcome", "Clashes", "Profiles", "Alts", "Plugins", "APIReport", "Donators", "Notes", "TestBox", "Win", "Tour" }
DUI.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")) or "dev"
DUI.MEDIA = "Interface\\AddOns\\DaylightUI\\Media\\"

-- Text colored letter by letter along the logo's sweep: blue, purple, pink,
-- orange (same stops as Style.GRADIENT_FILE). Per letter rather than per
-- byte, so other alphabets (zone names) stay intact.
local SWEEP = { { 30, 144, 255 }, { 162, 94, 199 }, { 230, 90, 114 }, { 255, 154, 31 } }

function DUI.GradientText(text)
    local SWEEP = DUI.Gilt and DUI.Gilt.On() and DUI.Gilt.SWEEP or SWEEP
    local chars, out = {}, {}
    for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = c end
    local n = #chars
    for i = 1, n do
        local t = n > 1 and (i - 1) / (n - 1) * (#SWEEP - 1) or 0
        local k = math.min(math.floor(t) + 1, #SWEEP - 1)
        local f, a, b = t - (k - 1), SWEEP[k], SWEEP[k + 1]
        out[i] = string.format("|cff%02x%02x%02x%s", a[1] + (b[1] - a[1]) * f + 0.5,
            a[2] + (b[2] - a[2]) * f + 0.5, a[3] + (b[3] - a[3]) * f + 0.5, chars[i])
    end
    return table.concat(out) .. "|r"
end

-- Aura-style time left in whole units, the largest that fits ("55s", "3m").
-- Shared by the buff bar and totem timers. Rounded up to the second like the
-- aura buttons' own text (Style.DURATION_STEPS); nothing at 0, since "0s" reads as ended.
function DUI.FormatTime(seconds)
    seconds = tonumber(seconds)
    if not seconds or seconds <= 0 then return "" end
    seconds = math.ceil(seconds)
    if seconds < 60 then return string.format("%ds", seconds) end
    -- Minutes up to two hours: in whole hours, 90 minutes would read "1h".
    if seconds < 7200 then return string.format("%dm", math.floor(seconds / 60)) end
    if seconds < 86400 then return string.format("%dh", math.floor(seconds / 3600)) end
    return string.format("%dd", math.floor(seconds / 86400))
end

-- A clock in minutes and seconds (178 -> "2:58"), seconds floored. Returns ""
-- for nil, a secret or a negative number. Round first if you want rounding.
function DUI.FormatClock(seconds)
    if type(seconds) ~= "number" or (issecretvalue and issecretvalue(seconds)) or seconds < 0 then return "" end
    seconds = math.floor(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- A whole number with the client's thousands separator (1234567 -> "1,234,567").
local function thousands(n)
    local fn = FormatLargeNumber or BreakUpLargeNumbers
    if type(fn) == "function" then
        local ok, s = pcall(fn, n)
        if ok and type(s) == "string" then return s end
    end
    local s, k = tostring(n), 0
    repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
    return s
end
DUI.Thousands = thousands

-- An inline coin as tall as the text. The gap before it comes from the art
-- (texture coords -4..60 of the 64 px file, which moves the coin's own
-- transparent edge to the left), never from an x offset. The client draws an
-- offset but leaves it out of the text's width, so right-aligned money (the
-- bag footer) had its last coin hanging past the edge.
function DUI.CoinIcon(kind)
    return "|T" .. DUI.MEDIA .. "coin-" .. kind .. ".png:0:0:0:0:64:64:-4:60:0:64|t"
end
local function coinPart(n, kind) return n .. DUI.CoinIcon(kind) end

-- The game's colorblind mode: its setting, or the old global some clients still set.
local function colorblind()
    if ENABLE_COLORBLIND_MODE == "1" then return true end
    if type(C_CVar) == "table" and type(C_CVar.GetCVarBool) == "function" then
        local ok, on = pcall(C_CVar.GetCVarBool, "colorblindMode")
        return ok and on == true
    end
    return false
end

-- Money in copper with our own inline coins, laid out like the game's
-- GetMoneyString(amount, true): "1,234g 5s 6c", zero parts left out, just
-- copper for zero. Nil, negative or non-numbers count as 0. With the game's
-- colorblind mode on, the game's own text version is used instead. A secret
-- amount can't be split into coins (that's math), so it returns empty text.
function DUI.MoneyString(amount)
    if issecretvalue and issecretvalue(amount) then return "" end
    amount = (type(amount) == "number" and amount > 0) and math.floor(amount) or 0
    if colorblind() and type(GetMoneyString) == "function" then
        local ok, s = pcall(GetMoneyString, amount, true)
        if ok and type(s) == "string" then return s end
    end
    local gold, silver, copper = math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = coinPart(thousands(gold), "gold") end
    if silver > 0 then parts[#parts + 1] = coinPart(silver, "silver") end
    if copper > 0 or #parts == 0 then parts[#parts + 1] = coinPart(copper, "copper") end
    return table.concat(parts, " ")
end

local PRINT_LABEL =DUI.GradientText("DaylightUI") .. ":"

function DUI.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PRINT_LABEL .. " " .. tostring(msg))
end

-- A unit's name for Daylight UI's frames, in the name style picked for that
-- frame ("Bone Money", "B. Money"...; on this client the second name value is
-- a surname, not a realm). A secret name (in combat, in some places) can't be
-- cut or joined, so it's returned as the first name alone, as the game gives it.
-- Each element has its own style (general.lastNames.<element>). element is
-- passed for nameplates and tooltips, otherwise derived from the unit token
-- (party1 -> "party", raid7 -> "raid", boss2 -> "boss").
-- Total RP 3 (totalRP3 3.5.4, Core/Player.lua): a player with a roleplay
-- profile (not the default one, whose id ends in "*") shows the name from it,
-- written in the same style. Only through its public calls,
-- each in a pcall, and a secret name never reaches it. Its Player objects
-- hold no state, so one per character is cached.
local rpPlayers = {}
local function plainString(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return type(v) == "string" and v ~= "" and v or nil
end
local function roleplayName(unit)
    local TRP = AddOn_TotalRP3
    if type(TRP) ~= "table" or type(TRP.Player) ~= "table" or type(TRP3_NameUtil) ~= "table" or type(TRP3_API) ~= "table" then return nil end
    if DUI.DB.General().rpNames == false then return nil end
    local okP, isPlayer = pcall(UnitIsPlayer, unit)
    if not okP or isPlayer ~= true then return nil end
    local okI, id = pcall(TRP3_NameUtil.GetQualifiedName, unit)
    id = okI and plainString(id) or nil
    if not id then return nil end
    local ok, name, last = pcall(function()
        local reg, prof = TRP3_API.register, TRP3_API.profile
        local player = rpPlayers[id]
        if not player then
            local me = TRP.Player.GetCurrentUser and TRP.Player.GetCurrentUser()
            if not (me and me.GetCharacterID and me:GetCharacterID() == id) and not (reg and reg.isUnitIDKnown(id)) then return nil end
            player = TRP.Player.CreateFromCharacterID(id)
            rpPlayers[id] = player
        end
        if prof and prof.isDefaultProfile(player:GetProfileID()) then return nil end
        return player:GetFirstName() or player:GetRoleplayingName(), player:GetLastName()
    end)
    if not ok then return nil end
    return plainString(name), plainString(last)
end

-- New data from Total RP 3 (someone's profile arrived, you switched yours).
-- Frames are told at most once a second (NamesChanged), not per message.
local namesSoon = false
function DUI.RoleplayNamesChanged()
    if namesSoon then return end
    namesSoon = true
    C_Timer.After(1, function()
        namesSoon = false
        DUI.Fire("NamesChanged")
    end)
end

-- How a player's name is written, per element (general.lastNames.<element>).
-- Labels show the shape; the option menus list them in this order.
DUI.NAME_STYLES = { full = "First Last", first = "First", last = "Last",
    initialLast = "F. Last", firstInitial = "First L.", initials = "F. L." }
DUI.NAME_STYLE_ORDER = { "full", "first", "last", "initialLast", "firstInitial", "initials" }

-- The options row that picks an element's style, the same on every page that
-- shows names. where finishes the sentence ("on this frame"); extra fields
-- (hidden, disabled, kinds...) are copied onto the row.
function DUI.NameStyleOption(element, where, extra)
    local path = "lastNames." .. element
    local row = { type = "dropdown", key = path, label = "Name style",
        values = DUI.NAME_STYLES, order = DUI.NAME_STYLE_ORDER,
        desc = "How players' names are written " .. where .. ": in full, only the first or last name, "
            .. "or shortened to initials. Where the game hides names (in combat, in places) only the first name shows.",
        get = function() return DUI.NameStyle(element) end,
        set = function(v) DUI:Set("general", path, v) end,
        default = function() return DUI.DB.GENERAL_DEFAULTS.lastNames[element] end }
    for k, v in pairs(extra or {}) do row[k] = v end
    -- Retail has no last names to style.
    if DUI.IS_RETAIL then row.hidden = function() return true end end
    -- key = false: a page whose keys all live in its own module (the meters)
    -- reads and writes through get and set alone.
    if row.key == false then row.key = nil end
    return row
end

-- The style an element uses. Profiles saved before the styles held a plain
-- on/off switch (on = first and last), which still reads right.
function DUI.NameStyle(element)
    local on = DUI.DB.General().lastNames
    local v = type(on) == "table" and on[element] or nil
    if v == true then return "full" end
    if type(v) == "string" and DUI.NAME_STYLES[v] then return v end
    return "first"
end

-- A name's first letter with a dot. Takes the whole UTF-8 letter, so names
-- like "Élodie" keep their accent.
local function initial(word)
    local letter = word:match("^[%z\1-\127\194-\244][\128-\191]*")
    return letter and (letter .. ".") or word
end

-- A name's words, and the first letters of the capitalized ones as initials.
-- Small joining words ("of", "the") have no initial.
local function nameWords(text)
    local words = {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    return words
end
local function initialsOf(words, from, to)
    local out = {}
    for i = from, to do
        local letter = words[i]:match("^[%z\1-\127\194-\244][\128-\191]*")
        if letter and letter:lower() ~= letter then out[#out + 1] = letter .. "." end
    end
    return table.concat(out, " ")
end

-- A long name made short: its last word whole and the words before it as
-- initials, so "Scarlet Crusade Commander" reads "S. C. Commander". One word,
-- or a secret name (it can't be looked at): as given.
function DUI.ShortenName(text)
    if not plainString(text) then return text end
    local words = nameWords(text)
    if #words < 2 then return text end
    local lead = initialsOf(words, 1, #words - 1)
    return lead ~= "" and (lead .. " " .. words[#words]) or words[#words]
end

-- A name with no last name of its own (a creature: "Veteran Guard Thomas")
-- in a style: its last word stands for the last name. "first" and "full"
-- keep it whole, so a mob's name never shrinks to its first word.
local function styleOneName(name, style)
    local words = nameWords(name)
    if #words < 2 or style == "first" or style == "full" then return name end
    if style == "last" then return words[#words] end
    if style == "initialLast" then return DUI.ShortenName(name) end
    local tail = initialsOf(words, 2, #words)
    if style == "firstInitial" then return tail ~= "" and (words[1] .. " " .. tail) or name end
    if style == "initials" then
        local all = initialsOf(words, 1, #words)
        return all ~= "" and all or name
    end
    return name
end

-- first and last written in a style. A secret name (it can't be cut or
-- joined): the first name as given. No last name (most creatures): the
-- first name's own words in the style.
function DUI.StyleName(first, last, style)
    if not plainString(first) then return first end
    if issecretvalue and issecretvalue(last) then return first end
    if type(last) ~= "string" or last == "" then return styleOneName(first, style) end
    if style == "first" then return first end
    if style == "last" then return last end
    if style == "initialLast" then return initial(first) .. " " .. last end
    if style == "firstInitial" then return first .. " " .. initial(last) end
    if style == "initials" then return initial(first) .. " " .. initial(last) end
    return first .. " " .. last
end

-- A unit's first and last name. On retail the client's second value is the
-- unit's realm, so there is no last name.
function DUI.FullName(unit)
    if type(UnitFullName) ~= "function" then return (UnitName(unit)) end
    local first, last = UnitFullName(unit)
    if DUI.IS_RETAIL then return first, nil end
    return first, last
end

-- Retail: the name the way the game's own frames write it, with its mark for a
-- player from another realm (NameUtil.FormatUnitNameForDisplay).
local function retailName(unit, style)
    local name, realm = UnitName(unit)
    if not plainString(name) then return name end
    local rpFirst, rpLast = roleplayName(unit)
    if rpFirst then return DUI.StyleName(rpFirst, rpLast, style) end
    name = DUI.StyleName(name, nil, style)
    if not DUI.IsSecret(realm) and type(realm) == "string" and realm ~= "" and type(FOREIGN_SERVER_LABEL) == "string" then
        local relation
        if type(UnitRealmRelationship) == "function" then relation = UnitRealmRelationship(unit) end
        if DUI.IsSecret(relation) or relation ~= LE_REALM_RELATION_VIRTUAL then name = name .. FOREIGN_SERVER_LABEL end
    end
    return name
end

function DUI.UnitName(unit, element)
    if type(UnitFullName) ~= "function" then return UnitName(unit) end
    element = element or (type(unit) == "string" and unit:match("^(%a+)%d*$")) or unit
    local style = DUI.NameStyle(element)
    if DUI.IS_RETAIL then return retailName(unit, style) end
    local first, last = UnitFullName(unit)
    if plainString(first) then
        local rpFirst, rpLast = roleplayName(unit)
        if rpFirst then return DUI.StyleName(rpFirst, rpLast, style) end
    end
    return DUI.StyleName(first, last, style)
end

-- How hard a unit is for you, as { r, g, b }, the way the game's own target
-- frame does it: the server's answer for the unit
-- (C_PlayerInfo.GetContentDifficultyCreatureForPlayer, then
-- GetDifficultyColor). GetCreatureDifficultyColor(level) is retail's level
-- math (it grays out anything past the quest trivial range, so a level 42
-- saw a green 36 as gray) and is only used for samples with no unit. Nil
-- when neither answers.
function DUI.LevelColor(unit, level)
    if type(unit) == "string" and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyCreatureForPlayer
        and type(GetDifficultyColor) == "function" then
        local ok, d = pcall(C_PlayerInfo.GetContentDifficultyCreatureForPlayer, unit)
        if ok and type(d) == "number" and not (issecretvalue and issecretvalue(d)) then
            local okC, c = pcall(GetDifficultyColor, d)
            if okC and type(c) == "table" then return c end
        end
    end
    if type(level) ~= "number" or (issecretvalue and issecretvalue(level))
        or type(GetCreatureDifficultyColor) ~= "function" then return nil end
    local ok, c = pcall(GetCreatureDifficultyColor, level)
    if ok and type(c) == "table" then return c end
    return nil
end

-- A piece of gear's item level (weapons and armor, not shirts or tabards).
-- Nil for anything else, or when not loaded yet. Shared by the tooltip and
-- the bags. Secret-safe: a secret answer counts as no answer.
DUI.LEVEL_CLASSES = { [2] = true, [4] = true }
DUI.NO_LEVEL = { [""] = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BODY = true, INVTYPE_TABARD = true }
local function plainValue(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
local function hasLevel(link)
    if (type(link) ~= "string" and type(link) ~= "number") or not (C_Item and C_Item.GetItemInfoInstant) then return false end
    local ok, _, _, _, equip, _, class = pcall(C_Item.GetItemInfoInstant, link)
    equip, class = ok and plainValue(equip) or nil, ok and plainValue(class) or nil
    return DUI.LEVEL_CLASSES[class] == true and type(equip) == "string" and not DUI.NO_LEVEL[equip]
end
function DUI.ItemLevel(link)
    if not hasLevel(link) then return nil end
    local level
    if C_Item.GetDetailedItemLevelInfo then
        local okL, v = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if okL then level = plainValue(v) end
    end
    if type(level) ~= "number" and C_Item.GetItemInfo then
        local okI, _, _, _, v = pcall(C_Item.GetItemInfo, link)
        if okI then level = plainValue(v) end
    end
    if type(level) == "number" and level > 0 then return level end
    return nil
end

-- The level an item's own tooltip data gives, or nil. "Item Level 79 (541)" is 79.
DUI.LEVEL_LINE = 31
function DUI.TooltipLevel(data)
    local lines = type(data) == "table" and plainValue(data.lines) or nil
    if type(lines) ~= "table" then return nil end
    local kind = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemLevel or DUI.LEVEL_LINE
    for _, line in ipairs(lines) do
        if plainValue(line.type) == kind then
            local text = plainValue(line.leftText)
            text = type(text) == "string" and text:gsub("|c%x%x%x%x%x%x%x%x", "") or ""
            return tonumber(text:match("%d+"))
        end
    end
    return nil
end

-- A bag item's level. Retail scaled old gear down, and a link alone can still give the
-- level from before (541 for a cloak that is 79), so there the item in the slot is
-- asked: its tooltip's own number, kept per link until something can change it.
local slotLevels, slotLevelCount = {}, 0
DUI.SLOT_LEVELS_MAX = 2000
function DUI.SlotLevel(bag, slot, link)
    if not DUI.IS_RETAIL then return DUI.ItemLevel(link) end
    if not hasLevel(link) then return nil end
    if slotLevels[link] then return slotLevels[link] end
    local tip = C_TooltipInfo and C_TooltipInfo.GetBagItem
    if tip then
        local ok, data = DUI.SafeReturn(tip, bag, slot)
        local level = ok and DUI.TooltipLevel(plainValue(data)) or nil
        if level then
            if slotLevelCount >= DUI.SLOT_LEVELS_MAX then wipe(slotLevels); slotLevelCount = 0 end
            slotLevels[link], slotLevelCount = level, slotLevelCount + 1
            return level
        end
    end
    if C_Item.GetCurrentItemLevel and ItemLocation then
        local ok, level = DUI.SafeReturn(function()
            local at = ItemLocation:CreateFromBagAndSlot(bag, slot)
            return C_Item.DoesItemExist(at) and C_Item.GetCurrentItemLevel(at) or nil
        end)
        level = ok and plainValue(level) or nil
        if type(level) == "number" and level > 0 then return level end
    end
    return DUI.ItemLevel(link)
end
local function forgetSlotLevels() wipe(slotLevels); slotLevelCount = 0 end

-- A game format string ("You receive loot: %sx%d.") as a Lua pattern with
-- its holes as captures; positional holes ("%1$s") too. Nil for anything but
-- a string.
function DUI.GamePattern(fmt)
    if type(fmt) ~= "string" then return nil end
    -- Drop the positions first: escaping the "$" below would leave a bare "%1",
    -- which Lua reads as a back-reference.
    local p = fmt:gsub("%%%d+%$", "%%")
    p = p:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    -- A decimal (the reputation bonus lines' "%.1f", its dot escaped above).
    -- "%.2g" is how the game writes cast times and cooldowns ("2.5 sec cast").
    p = p:gsub("%%%d?%$?%%%.%d+[fg]", "([%%d%%.,]+)"):gsub("%%%d?%$?[fg]", "([%%d%%.,]+)")
    p = p:gsub("%%%d?%$?s", "(.+)"):gsub("%%%d?%$?d", "(%%d+)")
    -- "%c" is the plus or minus in front of an item's stat ("%c%s Strength").
    p = p:gsub("%%%d?%$?c", "([%%+%%-])")
    return p
end

-- Runs fn; an error goes to the client's error handler instead of stopping
-- the caller. The stack is appended to the message, since a plain pcall
-- loses it and every report would point here. A secret message is passed on
-- as is (tostring on one may error). The stack itself may come back secret
-- once a secret was touched, and is dropped then so the report stays plain
-- and each error keeps its own count.
local function isSecretValue(v) return DUI.IsSecret(v) end
-- First lines already kept with their stack. A repeat skips debugstack: an
-- error in a per-frame or per-event handler can repeat thousands of times,
-- and walking the stack each time would turn one bug into a frame-rate drop.
-- The entry keeps the stack of its first time.
local stacked = {}
local function withStack(err)
    if isSecretValue(err) then return err end
    local text = tostring(err)
    if stacked[string.match(text, "^[^\n]*")] then return text end
    if type(debugstack) == "function" then
        local stack = debugstack(2)
        if not isSecretValue(stack) then return text .. "\n" .. stack end
    end
    return text
end

-- One report per error, not a flood. The same message (its first line: file,
-- line and text) is reported the 1st, 10th, 100th and 1000th time in a
-- session, repeats with their count. A player hitting one in a battleground
-- sees it once, and BugSack still learns how often it happened.
local seen = {}
local REPORT_AT = { [1] = true, [10] = true, [100] = true, [1000] = true }

-- The session's errors for /dui bug, the latest last: one entry per message
-- (its first line) with its count, when it was last seen and the stack of its
-- first time. The oldest drop off past ERROR_LOG_MAX. A repeat only bumps the
-- count and time, and moves the entry to the end unless it is already there.
DUI.ERROR_LOG_MAX = 20
local errorLog, errorIndex = {}, {}
local function remember(key, n, stack, raw)
    local entry = errorIndex[key]
    if entry then
        entry.count, entry.at = n, time()
        if errorLog[#errorLog] ~= entry then
            for i = 1, #errorLog do
                if errorLog[i] == entry then table.remove(errorLog, i); break end
            end
            errorLog[#errorLog + 1] = entry
        end
        return entry
    end
    entry = { text = key, raw = raw, count = n, stack = stack, at = time() }
    errorIndex[key] = entry
    if raw then stacked[raw] = true end
    errorLog[#errorLog + 1] = entry
    if #errorLog > DUI.ERROR_LOG_MAX then
        local old = table.remove(errorLog, 1)
        errorIndex[old.text] = nil
        -- Dropped from the log: its next time starts a fresh entry, stack and all.
        if old.raw then stacked[old.raw] = nil end
    end
    return entry
end
function DUI.Errors() return errorLog end

local function report(ok, err, label)
    if not ok then
        -- A secret report can't be read for its first line, so those share one count
        -- and pass through unchanged.
        if isSecretValue(err) then
            local n = (seen["<secret>"] or 0) + 1
            seen["<secret>"] = n
            if REPORT_AT[n] then geterrorhandler()(err) end
            return ok
        end
        local text = tostring(err)
        local raw = string.match(text, "^[^\n]*")
        -- Prefix a plugin's name so players report it to the right author.
        local key = raw
        if label then text, key = label .. ": " .. text, label .. ": " .. raw end
        local n = (seen[key] or 0) + 1
        seen[key] = n
        local entry = remember(key, n, string.sub(text, #key + 2), raw)
        if REPORT_AT[n] then
            -- A repeat came without its stack: hand on the one kept from its first time.
            if n > 1 and entry.stack ~= "" then text = key .. "\n" .. entry.stack end
            geterrorhandler()(n == 1 and text or ("(seen " .. n .. " times) " .. text))
        end
    end
    return ok
end

function DUI.SafeCall(fn, ...)
    return report(xpcall(fn, withStack, ...))
end

-- Keeps an error for /dui bug without handing it to the error handler: for a
-- failure that already has its own one-line message (another addon's window
-- changed and its skin was left off), where an error box would only blame
-- the wrong addon.
function DUI.NoteError(err)
    if isSecretValue(err) then return end
    local text = tostring(err)
    local key = string.match(text, "^[^\n]*")
    local n = (seen[key] or 0) + 1
    seen[key] = n
    remember(key, n, string.sub(text, #key + 2), key)
end

-- SafeCall for a call whose answer is needed: true and what fn returned, or
-- false once the error is reported.
local function reportReturn(ok, ...)
    if ok then return true, ... end
    return report(false, (...))
end
function DUI.SafeReturn(fn, ...)
    return reportReturn(xpcall(fn, withStack, ...))
end

-- SafeCall with the report prefixed by label (a plugin's name).
-- While /dui plugintime measures, DUI.callClock(label, ms) hears how long
-- each call took; otherwise nothing is timed.
function DUI.SafeCallAs(label, fn, ...)
    local clock = DUI.callClock
    if clock then
        local t0 = debugprofilestop()
        local ok, err = xpcall(fn, withStack, ...)
        clock(label, debugprofilestop() - t0)
        return report(ok, err, label)
    end
    local ok, err = xpcall(fn, withStack, ...)
    return report(ok, err, label)
end

-- Calls a module's own function (OnEnable, OnSettingChanged, OnStyleChanged).
-- Errors from a plugin's module (DUI.RegisterPlugin) carry the plugin's name.
local function moduleCall(mod, fn, ...)
    if mod.pluginTitle then return DUI.SafeCallAs(mod.pluginTitle, fn, ...) end
    return DUI.SafeCall(fn, ...)
end

-- Client events: one hidden frame, handlers called with (event, ...).

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}
local lastHandlers = {} -- event -> handlers that run after all the others

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    for i = 1, #list do DUI.SafeCall(list[i], event, ...) end
    local tail = lastHandlers[event]
    if tail then
        for i = 1, #tail do DUI.SafeCall(tail[i], event, ...) end
    end
end)

-- Runs the handlers of a client event the client won't send for a change
-- made from code (UIParent:SetScale fires no UI_SCALE_CHANGED).
function DUI.RunEvent(event, ...)
    if eventHandlers[event] then eventFrame:GetScript("OnEvent")(eventFrame, event, ...) end
end

-- last: run after every other handler of the event, whenever those were
-- registered (the logout strip, so the others still see full settings).
-- Returns false for an event this client doesn't have, instead of erroring,
-- so callers can list events from other game versions without guarding each.
function DUI.RegisterEvent(event, fn, last)
    local list = eventHandlers[event]
    if not list then
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return false end
        list = {}
        eventHandlers[event] = list
    end
    if last then
        local tail = lastHandlers[event] or {}
        lastHandlers[event] = tail
        tail[#tail + 1] = fn
    else
        list[#list + 1] = fn
    end
    return true
end

-- A unit event for the given units only (up to two, as the client allows). The
-- client filters it, so the same event for every nameplate or raid member never
-- reaches Lua. Handlers are called with (event, ...). Returns false for an
-- event this client doesn't have.
local unitEventFrames = {}
function DUI.RegisterUnitEvent(event, fn, unit1, unit2)
    local key = event .. ":" .. tostring(unit1) .. ":" .. tostring(unit2)
    local e = unitEventFrames[key]
    if not e then
        local f = CreateFrame("Frame")
        local ok
        if unit2 then
            ok = pcall(f.RegisterUnitEvent, f, event, unit1, unit2)
        else
            ok = pcall(f.RegisterUnitEvent, f, event, unit1)
        end
        if not ok then return false end
        local list = {}
        e = { frame = f, list = list }
        f:SetScript("OnEvent", function(_, ev, ...)
            for i = 1, #list do DUI.SafeCall(list[i], ev, ...) end
        end)
        unitEventFrames[key] = e
    end
    e.list[#e.list + 1] = fn
    return true
end

-- Whether v is a secret value. Every file that handles game values reads it
-- through here, so there's one place to change if the client's rules move.
function DUI.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

-- A cooldown's start as the game means it. The game counts it in 32-bit
-- milliseconds since the computer started, so a long cooldown begun before a
-- restart (a 3-day item) comes back 2^32 ms (~49.7 days) late, and a sweep set
-- from it reads the whole duration. The real start is then before zero. A start
-- a little ahead of the clock is real (lag, a cooldown that waits for its buff),
-- so only one weeks ahead is taken for the wrap.
DUI.CLOCK_WRAP = 2 ^ 32 / 1000
function DUI.CooldownStart(start)
    if type(start) ~= "number" or DUI.IsSecret(start) then return start end
    if start - GetTime() > DUI.CLOCK_WRAP / 2 then return start - DUI.CLOCK_WRAP end
    return start
end

-- Whether t is a table addon code may read. The client locks some of its own
-- tables against tainted code (settablesecurity): any read of one errors, and
-- only canaccesstable tells them apart. canaccesstable refuses a secret.
function DUI.Readable(t)
    if type(t) ~= "table" or DUI.IsSecret(t) then return false end
    return type(canaccesstable) ~= "function" or canaccesstable(t) == true
end

-- Wraps fn so that however many times the result is called in one frame, fn
-- runs once, on the next frame. For handlers that react to bursts of events.
function DUI.Soon(fn)
    local armed = false
    local function run()
        armed = false
        fn()
    end
    return function()
        if armed then return end
        armed = true
        C_Timer.After(0, run)
    end
end

-- Hold to repeat, for the controller's left and right and the frame editor's
-- nudges. DUI.Repeat runs step() at once, then again after wait seconds, then
-- once every `every` seconds. It stops as soon as held() returns false.
-- Starting a new hold ends the one before. It returns the hold, and
-- DUI.StopRepeat(hold) ends that hold if it's still the one running. The
-- frame that drives it is shown only while something is held.
local repeating, repeatDriver

local function repeatTick(self, dt)
    local r = repeating
    if not r or not r.held() then
        repeating = nil
        self:Hide()
        return
    end
    r.left = r.left - dt
    if r.left > 0 then return end
    r.left = r.every
    r.step()
end

function DUI.Repeat(step, held, wait, every)
    if not repeatDriver then
        repeatDriver = CreateFrame("Frame", nil, UIParent)
        repeatDriver:Hide()
        repeatDriver:SetScript("OnUpdate", repeatTick)
    end
    local r = { step = step, held = held, left = wait, every = every }
    repeating = r
    step()
    if repeating == r then repeatDriver:Show() end
    return r
end

function DUI.StopRepeat(r)
    if r == nil or repeating ~= r then return end
    repeating = nil
    if repeatDriver then repeatDriver:Hide() end
end

-- The frame that drives the hold, for the tests.
function DUI.RepeatDriver() return repeatDriver end

-- Internal callbacks between core files and modules.

local callbacks = {}

function DUI.On(name, fn)
    local list = callbacks[name]
    if not list then list = {}; callbacks[name] = list end
    list[#list + 1] = fn
end

function DUI.Fire(name, ...)
    local list = callbacks[name]
    if not list then return end
    for i = 1, #list do DUI.SafeCall(list[i], ...) end
end

-- Messages in the middle of the screen. The game's error frame
-- (UIErrorsMixin:TryDisplayMessage) skips every message type listed in its
-- global BLACK_LISTED_MESSAGE_TYPES, voice line included. Several of our
-- features hide types this way (QoL's quiet errors and error text, Quests'
-- progress lines). Each registers a claim here, so dropping one claim never
-- brings back a line another feature still draws. The game's own entries
-- are never written. A fallback claim loses to any other: the error text
-- claims every type and draws the ones nobody else wants. No hooks, and
-- nothing is read but the type id.

local claims = {} -- [type id] = { [owner] = "main" | "fallback" }
local written = {} -- [type id] = true for entries we wrote on the game's list
local listed -- the list `written` refers to

local function messageList()
    local t = _G.BLACK_LISTED_MESSAGE_TYPES
    if type(t) ~= "table" then return nil end
    if t ~= listed then listed, written = t, {} end
    return t
end

local function syncMessageType(id)
    local t = messageList()
    if not t then return end
    if claims[id] then
        if t[id] ~= true then
            t[id] = true
            written[id] = true
        end
    elseif written[id] then
        -- Removed rather than set to false: a value we wrote would make the game's
        -- handler run tainted for that message.
        t[id] = nil
        written[id] = nil
    end
end

local function plainId(id)
    return type(id) == "number" and not (issecretvalue and issecretvalue(id))
end

function DUI.ClaimMessageType(id, owner, fallback)
    if not plainId(id) then return end
    claims[id] = claims[id] or {}
    claims[id][owner] = fallback and "fallback" or "main"
    syncMessageType(id)
end

function DUI.ReleaseMessageType(id, owner)
    local c = plainId(id) and claims[id]
    if not c or not c[owner] then return end
    c[owner] = nil
    if not next(c) then claims[id] = nil end
    syncMessageType(id)
end

-- Who shows a type instead of the game's frame: "game" when the game hides it
-- itself, else a main claim, else the fallback. Nil means the game shows it.
function DUI.MessageTypeOwner(id)
    if not plainId(id) then return nil end
    local t = messageList()
    if t and t[id] == true and not written[id] then return "game" end
    local c = claims[id]
    if not c then return nil end
    local fallback
    for owner, kind in pairs(c) do
        if kind == "main" then return owner end
        fallback = owner
    end
    return fallback
end

-- The game briefly holds its messages back (UIErrorsMixin:GetMessagesSuppressed),
-- sound too, so whoever draws in its place does the same.
function DUI.GameMessagesSuppressed()
    local f = _G.UIErrorsFrame
    return type(f) == "table" and type(f.GetMessagesSuppressed) == "function" and f:GetMessagesSuppressed() == true
end

-- Plays the sound the game would play with a message (a voice line or a kit).
function DUI.PlayGameMessageSound(id)
    if not plainId(id) or type(GetGameMessageInfo) ~= "function" then return end
    local ok, _, kit, voice = pcall(GetGameMessageInfo, id)
    if not ok then return end
    if type(voice) == "number" and C_Sound and type(C_Sound.PlayVocalErrorSound) == "function" then
        DUI.SafeCall(C_Sound.PlayVocalErrorSound, voice)
    elseif type(kit) == "number" and type(PlaySound) == "function" then
        DUI.SafeCall(PlaySound, kit)
    end
end

-- One of our red error lines ("can't track more"). The error text draws it
-- when on, otherwise the game's frame does.
function DUI.ShowError(text)
    if type(DUI.errorText) == "function" and DUI.errorText(text) then return end
    local f = _G.UIErrorsFrame
    if type(f) == "table" and type(f.AddExternalErrorMessage) == "function" then f:AddExternalErrorMessage(text) end
end

-- The game's error frame is part of its base UI and loads before us. If a
-- client ever loads it later, apply the claims then.
DUI.RegisterEvent("ADDON_LOADED", function(_, name)
    if name ~= "Blizzard_UIErrorsFrame" then return end
    for id in pairs(claims) do syncMessageType(id) end
end)

-- After-combat queue. Protected work (anchoring, sizing, scale, attributes,
-- showing or hiding secure frames) goes through here. Out of combat it runs
-- now; in combat it waits for PLAYER_REGEN_ENABLED. A key makes a later call
-- replace an earlier queued one while keeping its place in the queue.

local queue, queuedIndex = {}, {}

function DUI.AfterCombat(fn, key)
    if not InCombatLockdown() then
        fn()
        return true
    end
    if key and queuedIndex[key] then
        queue[queuedIndex[key]] = fn
    else
        queue[#queue + 1] = fn
        if key then queuedIndex[key] = #queue end
    end
    return false
end

DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    local pending = queue
    queue, queuedIndex = {}, {}
    for i = 1, #pending do DUI.SafeCall(pending[i]) end
end)

-- After-restrictions queue. In combat and under the client's addon
-- restrictions (boss encounter, keystone, PvP match, restricted map, even
-- between fights) auras are secret, and the client refuses any addon call on
-- an aura button it created or anything we made on it ("bad self"). Restyling
-- those goes through here: it runs now when nothing is restricted, otherwise
-- waits until every restriction lifts. Keys work as in AfterCombat. Chat
-- lockdown doesn't count.

local R, RS = Enum and Enum.AddOnRestrictionType, Enum and Enum.AddOnRestrictionState
local RA = C_RestrictedActions
local active = {} -- [restriction type] = true, from the event's payload
local held, heldIndex = {}, {}

local function restrictedNow()
    for _ in pairs(active) do return true end
    return false
end

function DUI.Restricted()
    return InCombatLockdown() or restrictedNow()
end

function DUI.AfterRestrictions(fn, key)
    if not DUI.Restricted() then
        fn()
        return true
    end
    if key and heldIndex[key] then
        held[heldIndex[key]] = fn
    else
        held[#held + 1] = fn
        if key then heldIndex[key] = #held end
    end
    return false
end

local function releaseHeld()
    if DUI.Restricted() or #held == 0 then return end
    local pending = held
    held, heldIndex = {}, {}
    for i = 1, #pending do DUI.SafeCall(pending[i]) end
end

-- Reads the client's state outside the restriction event (inside it the
-- client always answers false, so the event's payload is used there).
local function readRestrictions()
    if not (R and RA and RA.IsAddOnRestrictionActive) then return end
    for name, t in pairs(R) do
        if name ~= "Chat" then active[t] = RA.IsAddOnRestrictionActive(t) == true or nil end
    end
end

DUI.RegisterEvent("PLAYER_ENTERING_WORLD", forgetSlotLevels)
DUI.RegisterEvent("PLAYER_LEVEL_UP", forgetSlotLevels)

if R and RS and RA and RA.IsAddOnRestrictionActive then
    DUI.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", function(_, t, state)
        if t == R.Chat then return end
        active[t] = (state ~= RS.Inactive) or nil
        releaseHeld()
    end)
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() readRestrictions(); releaseHeld() end)
    -- A /reload in a battleground: modules build at PLAYER_LOGIN, before
    -- PLAYER_ENTERING_WORLD, so this must already be known (registered before them).
    DUI.RegisterEvent("PLAYER_LOGIN", readRestrictions)
end
DUI.RegisterEvent("PLAYER_REGEN_ENABLED", releaseHeld)

-- /dui. Each part of the suite registers its own subcommands.

local commands, commandOrder = {}, {}

-- A typo prints only what a player needs. `/dui all` prints every command
-- (previews, diagnostics, dev tools). All of them run either way.
DUI.LISTED_COMMANDS = { [""] = true, unlock = true, test = true, leader = true }

-- help: its line in /dui's list, or a function returning it (looked up when
-- listed, so a core file's line is in the picked language).
function DUI.RegisterCommand(name, fn, help)
    commands[name] = { fn = fn, help = help }
    commandOrder[#commandOrder + 1] = name
end

-- Whether /dui <name> is taken (a plugin's word must not override a built-in one).
function DUI.HasCommand(name)
    return commands[string.lower(tostring(name))] ~= nil
end

local function printHelp(all)
    DUI.Print(L["Commands:"])
    for _, name in ipairs(commandOrder) do
        local help = commands[name].help
        if type(help) == "function" then help = help() end
        if help and (all or DUI.LISTED_COMMANDS[name]) then DUI.Print("  " .. help) end
    end
    if not all then DUI.Print("  " .. L["/dui all - every command"]) end
end

function DUI.RunCommand(msg)
    local cmd, rest = string.match(msg or "", "^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    local entry = commands[cmd]
    if entry then
        entry.fn(rest)
        return
    end
    printHelp(cmd == "all")
end

SLASH_DAYLIGHTUI1 = "/dui"
SlashCmdList.DAYLIGHTUI = DUI.RunCommand

-- Reload shortcuts. Leave /rl alone if another addon already owns it.
if not (type(hash_SlashCmdList) == "table" and hash_SlashCmdList["/RL"]) then
    SLASH_DAYLIGHTUIRELOAD1 = "/rl"
    SLASH_DAYLIGHTUIRELOAD2 = "/reloadui"
    SlashCmdList.DAYLIGHTUIRELOAD = function() ReloadUI() end
end

-- Modules. A module registers at file load and is enabled at PLAYER_LOGIN
-- (or right away if it registers later) with its settings table.

local modules, moduleOrder = {}, {}

function DUI:RegisterModule(name, def)
    assert(type(name) == "string" and name ~= "", "module name required")
    assert(not modules[name], "module already registered: " .. name)
    -- An addon that isn't a proper plugin gets its table back and nothing more.
    if DUI.Plugins and DUI.Plugins.Refused() then return def end
    def.name = name
    def.madeBy = DUI.Plugins and DUI.Plugins.Maker() or nil -- another addon's folder
    modules[name] = def
    moduleOrder[#moduleOrder + 1] = name
    if DUI.loggedIn then DUI.EnableModule(def) end
    return def
end

function DUI:GetModule(name) return modules[name] end

-- DaylightMogul's warehouse panel docks beside our bank window (its
-- Bridge/Bank.lua). Returns the frame while the Bags module is on and has
-- built it, else nil. Safe to call any time, never errors.
function DUI.BankWindow()
    local ok, f = pcall(function()
        local m = modules.Bags
        local bank = m and m.enabled and type(m.ns) == "table" and m.ns.Bank
        return type(bank) == "table" and bank.window or nil
    end)
    if ok and type(f) == "table" then return f end
    return nil
end

function DUI.Modules()
    local i = 0
    return function()
        i = i + 1
        local name = moduleOrder[i]
        if name then return name, modules[name] end
    end
end

-- A file missing from a module (an update caught halfway) would make every
-- call into it fail hundreds of times. Each module lists the parts its files
-- define, and with one missing it prints one line in chat and stays off.
function DUI.MissingParts(tbl, parts)
    local missing = {}
    for _, p in ipairs(parts or {}) do
        if tbl[p] == nil then missing[#missing + 1] = p end
    end
    return missing
end

local function restartLine(label, missing)
    DUI.Print(string.format(L["%s is missing %s: /reload, or restart the game if it stays."],
        label, table.concat(missing, ", ")))
end

function DUI.EnableModule(mod)
    if mod.enabled then return end
    if mod.ns and mod.parts then
        local missing = DUI.MissingParts(mod.ns, mod.parts)
        if #missing > 0 then return restartLine(mod.label or mod.name, missing) end
    end
    -- A plugin's module (def.plugin, Plugins.lua) stays off while its plugin
    -- does, and its pages go in the plugin's own section.
    if mod.plugin ~= nil and DUI.Plugins and not DUI.Plugins.Adopt(mod) then return end
    -- Settings plugins asked to add to this module (DaylightUI.API's AddDefaults).
    if DUI.APIReport and DUI.APIReport.ApplyDefaults then DUI.APIReport.ApplyDefaults(mod) end
    mod.db = DUI.DB.Module(mod.name, mod.defaults or {})
    mod.enabled = true
    if mod.options and DUI.Options then DUI.Options.RegisterModule(mod) end
    -- Plugins' settings held for a while (DaylightUI.API's Override) that waited
    -- for it go in before it builds anything.
    if DUI.APIReport and DUI.APIReport.ModuleUp then DUI.SafeCall(DUI.APIReport.ModuleUp, mod.name) end
    if mod.OnEnable then moduleCall(mod, mod.OnEnable, mod, mod.db) end
end

-- Settings access. scope is "general" or a module name; path is dotted.

local function scopeTable(scope)
    if scope == "general" then return DUI.DB.General() end
    local mod = modules[scope]
    if not (mod and mod.enabled) then return nil end
    DUI.DB.Root()
    return mod.db
end

function DUI:Get(scope, path)
    local t = scopeTable(scope)
    return t and DUI.DB.GetPath(t, path)
end

-- Repaints the core first ("RepaintCore": pixel math, then shells and fonts,
-- in file load order), then every module, then any other listeners. At most
-- once a frame, since dragging a slider changes the style on every step and
-- each repaint touches every frame.
local stylePending = false
local styleAsk = 0
-- A General setting repaints every window, frame and panel: tens of milliseconds a time. While a
-- slider is held down it waits, once, for the slider to be let go (FlushHeldStyle).
local styleHeld = false
function DUI.NotifyStyleChanged()
    if DUI.Options and DUI.Options.sliderHeld then
        styleHeld = true
        return
    end
    if stylePending then return end
    stylePending = true
    styleAsk = styleAsk + 1
    local ask = styleAsk
    C_Timer.After(0, function()
        if ask ~= styleAsk then return end
        stylePending = false
        DUI.RepaintStyle()
    end)
end

-- Forgets a repaint still waiting for the next frame.
local function dropRepaint()
    stylePending = false
    styleAsk = styleAsk + 1
end

function DUI.RepaintStyle()
    DUI.AfterCombat(function()
        -- A theme's colors go into the shared color tables first, so everything
        -- below paints with them.
        if DUI.Palette then DUI.Palette.Apply() end
        DUI.Fire("RepaintCore")
        for _, mod in DUI.Modules() do
            if mod.enabled and mod.OnStyleChanged then moduleCall(mod, mod.OnStyleChanged, mod) end
        end
        DUI.Fire("StyleChanged")
    end, "style")
end

-- General settings that don't trigger a repaint. Combat text reads its own on
-- every line, and repainting every frame per slider step lags badly. Anything
-- waiting on the repaint (the options window) handles it itself. The boss
-- timeline and warnings lay only themselves out again.
local OWN_REPAINT = { sct = true, bossTimeline = true, bossWarnings = true }
function DUI.NoRepaint(path) return OWN_REPAINT[path:match("^([^.]+)%.")] == true end

-- A slider held down in the options changes its setting at every step, many times a frame on a fast
-- machine, and most modules answer with a full refresh of everything they draw (the chat's fade
-- time re-dresses every chat frame). While one is held, a module hears about each setting at most
-- HELD_EVERY seconds apart, with the last value, so it ends on where the slider was let go.
DUI.HELD_EVERY = 0.1
local heldLast, heldQueued = {}, {}
local function tellModule(scope, mod, path, value)
    DUI.AfterCombat(function() moduleCall(mod, mod.OnSettingChanged, mod, path, value) end,
        "setting:" .. scope .. ":" .. path)
end
local function tellModuleHeld(scope, mod, path, value)
    local key = scope .. ":" .. path
    heldLast[key] = { value = value }
    if heldQueued[key] then return end
    heldQueued[key] = true
    C_Timer.After(DUI.HELD_EVERY, function()
        heldQueued[key] = nil
        local last = heldLast[key]
        heldLast[key] = nil
        if last then tellModule(scope, mod, path, last.value) end
    end)
end

-- The slider was let go: the repaint it held back.
function DUI.FlushHeldStyle()
    if not styleHeld then return end
    styleHeld = false
    DUI.NotifyStyleChanged()
end

-- Several settings written together (DUI.Batch): each module hears about them
-- once at the end instead of redrawing for every one. batched[scope] lists
-- its changed paths in order, each once.
local batched
local function tellBatch(scope, mod, paths)
    if mod.OnSettingsChanged then
        DUI.AfterCombat(function() moduleCall(mod, mod.OnSettingsChanged, mod, paths) end, "settings:" .. scope)
        return
    end
    local db = scopeTable(scope)
    for _, path in ipairs(paths) do tellModule(scope, mod, path, db and DUI.DB.GetPath(db, path)) end
end

-- Runs fn, then tells each module about every setting fn wrote, once per
-- module: one with OnSettingsChanged(mod, paths) gets the list in one call,
-- the others OnSettingChanged once per path. SettingChanged still fires for
-- each write as it happens. A batch inside a batch joins the outer one.
function DUI.Batch(fn)
    if batched then return DUI.SafeCall(fn) end
    batched = { order = {} }
    local ok = DUI.SafeCall(fn)
    local list = batched
    batched = nil
    for _, scope in ipairs(list.order) do
        local mod = modules[scope]
        if mod and mod.OnSettingChanged then tellBatch(scope, mod, list[scope].paths) end
    end
    return ok
end

function DUI:Set(scope, path, value)
    local t = scopeTable(scope)
    if not t then return false end
    DUI.DB.SetPath(t, path, value)
    DUI.DB.Keep()
    if scope == "general" then
        if not DUI.NoRepaint(path) then DUI.NotifyStyleChanged() end
    elseif batched then
        local b = batched[scope]
        if not b then
            b = { paths = {}, seen = {} }
            batched[scope] = b
            batched.order[#batched.order + 1] = scope
        end
        if not b.seen[path] then
            b.seen[path] = true
            b.paths[#b.paths + 1] = path
        end
    else
        local mod = modules[scope]
        if mod.OnSettingChanged then
            if DUI.Options and DUI.Options.sliderHeld and C_Timer then
                tellModuleHeld(scope, mod, path, value)
            else
                -- A plain change after the slider let go wins over the held step still waiting.
                heldLast[scope .. ":" .. path] = nil
                tellModule(scope, mod, path, value)
            end
        end
    end
    DUI.Fire("SettingChanged", scope, path, value)
    return true
end

-- Test mode: modules show their frames with sample data while it's on.
-- Showing frames without their units is protected, so it only starts out of
-- combat, and combat ends it.

DUI.testMode = false

function DUI.SetTestMode(on)
    on = on and true or false
    if on == DUI.testMode then return true end
    if on and InCombatLockdown() then
        DUI.Print(L["Can't preview frames during combat."])
        return false
    end
    DUI.testMode = on
    DUI.Fire("TestModeChanged", on)
    return true
end

DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if DUI.testMode then DUI.SetTestMode(false) end
end)

-- "/dui test raid" shows the sample group as a 40-player raid, even where
-- the raid tiles stand in for the party.
DUI.RegisterCommand("test", function(rest)
    local raid = string.lower(rest or "") == "raid"
    if DUI.testMode and raid ~= (DUI.testRaid == true) then
        DUI.SetTestMode(false) -- switching samples: off, then on again
    end
    DUI.testRaid = raid
    DUI.SetTestMode(not DUI.testMode)
end, function() return L["/dui test - preview every frame with sample units (/dui test raid: with a raid of forty)"] end)

-- Lifecycle

DUI.RegisterEvent("ADDON_LOADED", function(_, name)
    if name == ADDON_NAME then
        DUI.DB.Init()
        if DUI.Palette then DUI.Palette.Apply() end
        -- Nothing saved at all is a first install: Automatic follows the game there.
        DUI.AllowAutomatic(DUI.DB.Root(), DUI.DB.made == DUI.DB.Root())
        -- The language picked on Appearance, before any module file reads its text.
        DUI.UseLanguage(DUI.DB.Root())
        -- Before any module builds its text.
        DUI.Style.PickFont()
    end
end)

-- Pass Total RP 3 updates on to the frames (DUI.RoleplayNamesChanged, used by DUI.UnitName).
DUI.RegisterEvent("PLAYER_LOGIN", function()
    if type(TRP3_API) ~= "table" or type(TRP3_API.RegisterCallback) ~= "function" or type(TRP3_Addon) ~= "table" then return end
    local events = TRP3_Addon.Events or {}
    for _, e in ipairs({ "REGISTER_DATA_UPDATED", "REGISTER_PROFILES_LOADED", "REGISTER_PROFILE_DELETED" }) do
        if events[e] then DUI.SafeCall(TRP3_API.RegisterCallback, TRP3_Addon, events[e], DUI.RoleplayNamesChanged) end
    end
end)

DUI.RegisterEvent("PLAYER_LOGIN", function()
    -- The talent set is known now, so pick its profile before anything is built.
    -- The font is picked again even when the profile stays: a shared font from an
    -- addon that loads after Daylight UI only exists from now on, and aura numbers
    -- and the game's text take the font once, at login.
    DUI.DB.OnLogin()
    if DUI.Gilt then DUI.Gilt.Start() end
    -- The talent set's profile may have its own palette.
    if DUI.Palette then DUI.Palette.Apply() end
    DUI.Style.PickFont()
    -- Migrate old fade settings before any module merges its defaults.
    if DUI.FadeUpgrade then DUI.SafeCall(DUI.FadeUpgrade.Run, DUI.DB.Active()) end
    local missing = DUI.MissingParts(DUI, DUI.CORE_PARTS)
    if #missing > 0 then restartLine("DaylightUI", missing) end
    DUI.loggedIn = true
    if DUI.APIReport and DUI.APIReport.ModuleUp then DUI.SafeCall(DUI.APIReport.ModuleUp, "general") end
    if DUI.Plugins then DUI.SafeCall(DUI.Plugins.MoveFormerSpots) end
    -- The saved UI scale goes on and the core is painted before anything is built, so
    -- the modules are laid out once. A scale asked for while loading used to repaint
    -- everything a second time right after login.
    if DUI.Pixel and DUI.Pixel.Settle() then
        DUI.Fire("RepaintCore")
        dropRepaint()
    end
    -- Each separately, so one failing can't keep the rest from starting.
    for _, mod in DUI.Modules() do DUI.SafeCall(DUI.EnableModule, mod) end
    DUI.Fire("Login")
    DUI.Print(string.format(L["version %s loaded. Type %s for options."], DUI.VERSION, DUI.GradientText("/dui")))
end)

-- Last, so every other logout handler (chat history...) still sees full settings.
DUI.RegisterEvent("PLAYER_LOGOUT", function() DUI.DB.OnLogout() end, true)

-- Update check. Addons can't reach the internet, so, like DBM and Details,
-- copies tell each other their version over hidden addon messages (guild and
-- group). On seeing a newer one, say so once per session.

local PREFIX = "DaylightUI"
local toldUpdate = false
local lastSent = {}

-- "0.5.3" -> { 0, 5, 3 }; nil for "dev" or anything else odd.
local function parseVersion(v)
    if type(v) ~= "string" or not v:match("^%d+[%.%d]*$") then return nil end
    local parts = {}
    for n in v:gmatch("%d+") do parts[#parts + 1] = tonumber(n) end
    return parts
end

-- True when version a is newer than version b.
function DUI.IsNewerVersion(a, b)
    local pa, pb = parseVersion(a), parseVersion(b)
    if not pa or not pb then return false end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x > y end
    end
    return false
end

-- At most once a minute per channel so a busy roster doesn't spam.
local function sendVersion(channel)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local now = GetTime and GetTime() or 0
    if lastSent[channel] and now - lastSent[channel] < 60 then return end
    lastSent[channel] = now
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, "V:" .. DUI.VERSION, channel)
end

local function groupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

local function announce()
    if IsInGuild and IsInGuild() then sendVersion("GUILD") end
    local channel = groupChannel()
    if channel then sendVersion(channel) end
end

DUI.RegisterEvent("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
    -- The guild roster isn't ready right at login.
    C_Timer.After(10, announce)
end)

DUI.RegisterEvent("GROUP_ROSTER_UPDATE", function()
    local channel = groupChannel()
    if channel then sendVersion(channel) end
end)

-- Channels a reply can go back on. A whisper or custom channel would need a
-- target the event doesn't provide.
local ANSWER_ON = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }

DUI.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, msg, channel)
    if prefix ~= PREFIX or type(msg) ~= "string" then return end
    if issecretvalue and (issecretvalue(msg) or issecretvalue(channel)) then return end
    local theirs = msg:match("^V:(.+)$")
    if not theirs then return end
    if DUI.IsNewerVersion(theirs, DUI.VERSION) then
        if not toldUpdate then
            toldUpdate = true
            DUI.Print(DUI.Win.Parts.Hex(DUI.Style.INK.WARN) .. string.format(L["has an update! Please update (version %s is out)."], theirs) .. "|r")
        end
    elseif DUI.IsNewerVersion(DUI.VERSION, theirs) and type(channel) == "string" and ANSWER_ON[channel] then
        -- They're behind, so reply and they learn about ours too.
        sendVersion(channel)
    end
end)

-- When the game blocks something DaylightUI tried ("Interface action failed
-- because of an AddOn"), report what, once per thing per session, so it can
-- be found and fixed.
local reportedBlock, reportedStack = {}, false
local function blocked(_, addon, fn)
    if type(addon) ~= "string" or string.sub(addon, 1, 10) ~= "DaylightUI" then return end
    local key = tostring(fn)
    if reportedBlock[key] then return end
    reportedBlock[key] = true
    remember(string.format("the game blocked %s (%s)", key, addon), 1)
    DUI.Print(string.format(L["the game blocked %s (%s). Please report this."], key, addon))
    -- Where it came from, for the first one only (the rest share the cause), and
    -- only with the dev addon loaded. Players get one line, not a wall of stack
    -- traces (Skins/Engine.lua's Broke does the same).
    local dev = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("DaylightUI_Dev")
    if dev and not reportedStack and type(debugstack) == "function" then
        reportedStack = true
        DUI.Print(string.format(L["combat lockdown: %s. Called from:\n%s"], tostring(InCombatLockdown and InCombatLockdown()),
            tostring(debugstack(2, 8, 0))))
    end
end
DUI.RegisterEvent("ADDON_ACTION_BLOCKED", blocked)
DUI.RegisterEvent("ADDON_ACTION_FORBIDDEN", blocked)

-- The Quests module used to be able to hide the game's own quest areas on
-- the maps (the removed mapQuests.gameQuests, which set questPOI to 0 and
-- saved the player's value in DB.Root().questPOIWas), so restore it at login.
-- Its map marks and remembered quest givers were removed at the same time,
-- and their per-character lists (`DROPPED_QUEST_KEYS`) are cleared from every
-- character.
local DROPPED_QUEST_KEYS = { "questGiversSeen", "questPinsHidden", "questMarksHidden" }
DUI.RegisterEvent("PLAYER_LOGIN", function()
    local root = DUI.DB.Root()
    if type(root.characters) == "table" then
        for _, c in pairs(root.characters) do
            if type(c) == "table" then
                for _, k in ipairs(DROPPED_QUEST_KEYS) do c[k] = nil end
            end
        end
    end
    if root.questPOIWas == nil then return end
    if type(SetCVar) == "function" then SetCVar("questPOI", root.questPOIWas) end
    root.questPOIWas = nil
end)
