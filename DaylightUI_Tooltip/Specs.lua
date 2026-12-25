-- A player's talent spec on their tooltip on Forever, where the game's own
-- tooltip has none. Resting the mouse on someone near looks them up (the core's
-- Specs.lua); the talent tree with the most points names their spec ("Fury
-- Warrior").

local _, ns = ...
local DUI = DaylightUI
local Style = DUI.Style
local isSecret = DUI.IsSecret
local L = DUI.L

local Specs = {}
ns.TipSpecs = Specs

local function plain(v)
    if isSecret(v) then return nil end
    return v
end

-- Retail's own tooltip names the spec, with nothing to ask.
function Specs.On()
    local cfg = ns.Tooltip.Config()
    return not DUI.IS_RETAIL and type(cfg) == "table" and cfg.showSpec == true
end

-- ---------------------------------------------------------------------
-- Words
-- ---------------------------------------------------------------------

-- "Fury", "Warrior" -> "Fury Warrior", in the order the game's language has.
-- The game calls two trees "Feral Combat" and "Elemental Combat"; a rogue's
-- is "Combat" alone.
function Specs.Words(spec, class)
    spec = spec:match("^(%S.*) Combat$") or spec
    local order = type(PLAYER_LEVEL) == "string" and PLAYER_LEVEL or ""
    local s, c = order:find("%3$s", 1, true), order:find("%4$s", 1, true)
    if s and c and c < s then return class .. " " .. spec end
    return spec .. " " .. class
end

-- "5 / 46 / 0" with the biggest number in the accent.
function Specs.Points(data)
    local Hex = DUI.Win.Parts.Hex
    local parts = {}
    for i, n in ipairs(data.points) do
        parts[i] = i == data.top and Hex({ Style.Pop() }) .. n .. "|r" or tostring(n)
    end
    return table.concat(parts, " / ")
end

-- What's known of a unit, or nil.
function Specs.Of(unit)
    if not Specs.On() then return nil end
    return DUI.Specs.Of(unit)
end

-- Their spec and class as one name, or nil.
function Specs.NameOf(unit)
    local data = Specs.Of(unit)
    local class = data and data.spec and plain((UnitClass(unit)))
    if type(class) ~= "string" or class == "" then return nil end
    return Specs.Words(data.spec, class)
end

-- ---------------------------------------------------------------------
-- Asking, and the answer
-- ---------------------------------------------------------------------

function Specs.Watch() DUI.Specs.Listen("tooltip", Specs.On()) end

-- The unit the main tooltip shows, when it's still this player.
local function shownUnit(guid)
    local tip = GameTooltip
    if not Specs.On() or not tip:IsShown() then return nil end
    local unit = ns.RichRead.Unit(tip)
    if unit and DUI.Specs.GUID(unit) == guid then return unit end
    return nil
end

-- A unit's tooltip was filled: look up who the mouse rests on.
function Specs.Want(tip, unit)
    if tip ~= GameTooltip or not Specs.On() then return end
    local guid = DUI.Specs.GUID(unit)
    if guid then DUI.Specs.Want(unit, guid, shownUnit) end
end

-- The tooltip that's up for this player takes the news in.
DUI.On("SpecKnown", function(guid)
    local unit = shownUnit(guid)
    if not unit then return end
    local tip = GameTooltip
    if not ns.Rich.On(tip) then return Specs.Lines(tip, unit) end
    ns.Rich.Refresh(tip)
    ns.Rich.Build(tip, true)
    local p = ns.RichPanel.Get(tip)
    if p and p:IsShown() then ns.RichPanel.FadeBody(p) end
end)

-- ---------------------------------------------------------------------
-- Simple and Very simple
-- ---------------------------------------------------------------------

Specs.LABEL = (TALENTS or L["Talents"]) .. ":"

-- The class's name in the game's level line, or on a line of its own, becomes
-- the spec and class. A guild or title that has the class's name in it isn't
-- one of those.
local function classLine(tip, unit, name)
    local class, level = plain((UnitClass(unit))), plain(UnitLevel(unit))
    if type(class) ~= "string" or class == "" then return false end
    level = type(level) == "number" and level > 0 and tostring(level) or "??"
    local guild = ns.Tooltip.GuildOf(unit)
    for i = 2, plain(tip:NumLines()) or 0 do
        local line = ns.Tooltip.Line(tip, i)
        local text = line and plain(line:GetText())
        if type(text) == "string" and guild and text:sub(1, #guild) == guild then
            guild = nil
        elseif type(text) == "string" then
            if text:find(name, 1, true) then return true end
            local from, to = text:find(class, 1, true)
            if from and (text == class or text:find(level, 1, true)) then
                line:SetText(text:sub(1, from - 1) .. name .. text:sub(to + 1))
                return true
            end
        end
    end
    return false
end

-- Whether a line says only a class and one of its specs ("Fury Warrior"), as
-- retail writes it on a line of its own.
local function specLine(unit, text, from, to)
    local count = C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID
    local info = _G.GetSpecializationInfoForClassID
    local _, _, rawID = UnitClass(unit)
    local id = plain(rawID)
    if not DUI.IS_RETAIL or type(count) ~= "function" or type(info) ~= "function" or type(id) ~= "number" then return false end
    local rest = strtrim(text:sub(1, from - 1) .. text:sub(to + 1))
    local sex = plain(UnitSex(unit))
    for i = 1, count(id) or 0 do
        local _, name = info(id, i, sex)
        if type(name) == "string" and rest == name then return true end
    end
    return false
end

-- A player's class and spec in their class color: the whole line when it says
-- nothing else, else only those words in the level line. A guild can be named
-- like a class, so its line is passed over.
function Specs.Paint(tip, unit)
    if plain(UnitIsPlayer(unit)) ~= true then return end
    local rawClass, rawToken = UnitClass(unit)
    local class, token = plain(rawClass), plain(rawToken)
    if type(class) ~= "string" or class == "" or type(token) ~= "string" then return end
    local level = plain(UnitLevel(unit))
    level = type(level) == "number" and level > 0 and tostring(level) or "??"
    local full, guild = Specs.NameOf(unit), ns.Tooltip.GuildOf(unit)
    local r, g, b = Style.ClassTextColor(token)
    for i = 2, plain(tip:NumLines()) or 0 do
        local line = ns.Tooltip.Line(tip, i)
        local text = line and plain(line:GetText())
        if type(text) == "string" then
            local words = full and text:find(full, 1, true) and full or class
            local from, to = text:find(words, 1, true)
            if guild and text:sub(1, #guild) == guild then
                guild = nil
            elseif from and (text == words or specLine(unit, text, from, to)) then
                return line:SetTextColor(r, g, b)
            elseif from and text:find(level, 1, true) then
                -- Another addon may have colored it already.
                if not text:find("|c", 1, true) then
                    line:SetText(text:sub(1, from - 1) .. DUI.Win.Parts.Hex({ r, g, b }) .. words .. "|r" .. text:sub(to + 1))
                end
                return
            end
        end
    end
end

function Specs.Lines(tip, unit)
    if plain(UnitIsPlayer(unit)) ~= true then return end
    local data = Specs.Of(unit)
    if not (data and data.points) then return end
    local name = Specs.NameOf(unit)
    local text = Specs.Points(data)
    if name and not classLine(tip, unit, name) then
        text = (data.spec:match("^(%S.*) Combat$") or data.spec) .. " " .. text
    end
    local at
    for i = 2, plain(tip:NumLines()) or 0 do
        local line = ns.Tooltip.Line(tip, i)
        if line and plain(line:GetText()) == Specs.LABEL then at = i end
    end
    if at then
        ns.Tooltip.Line(tip, at, "Right"):SetText(text)
    else
        local r, g, b = Style.Accent()
        local ink = Style.INK.TEXT
        tip:AddDoubleLine(Specs.LABEL, text, r, g, b, ink[1], ink[2], ink[3])
    end
    if tip:IsShown() then tip:Show() end
end

-- ---------------------------------------------------------------------
-- The one question for players from before it
-- ---------------------------------------------------------------------

Specs.ASK_DELAY = 6 -- after a loading screen

local function ask()
    if DUI.IS_RETAIL or DUI:Get("Tooltip", "specAsk") ~= true or DUI.PrettyAside.Draws() then return end
    -- The welcome or the setup guide is up: at the next loading screen then.
    if DUI.Welcome.Running() or DUI.Welcome.Due() then return end
    -- Not in a dungeon or a battleground, where the battleground has a question
    -- of its own: leaving is a loading screen too.
    if IsInInstance() then return end
    local function done() DUI:Set("Tooltip", "specAsk", nil) end
    if Specs.On() then return done() end
    DUI.Widgets.Ask({
        key = "tipspec",
        text = L["Show players' talent specs on their tooltips, like \"Fury Warrior\"?"],
        yes = L["Turn on"],
        onYes = function()
            done()
            DUI:Set("Tooltip", "showSpec", true)
        end,
        onNo = done,
    })
end

DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if DUI.IS_RETAIL then return end
    C_Timer.After(Specs.ASK_DELAY, function()
        if DUI:Get("Tooltip", "specAsk") == true then DUI.AfterCombat(function() DUI.SafeCall(ask) end, "tooltip:specask") end
    end)
end)
