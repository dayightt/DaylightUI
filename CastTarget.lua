-- Who a cast is aimed at: the name in its class color, or "You". Shared by the
-- unit frames' cast bars and the nameplates. The game always answers these
-- secret, so nothing here is compared: the name goes straight to SetText, the
-- class through the game's own class color, and whether it's you into an alpha.

local _, DUI = ...
local Style = DUI.Style

local CT = {}
DUI.CastTarget = CT

local function classRGB(class)
    local col = C_ClassColor.GetClassColor(class)
    if type(col) ~= "table" then return nil end
    return col.r, col.g, col.b
end

local function paintClass(fs, class)
    if type(class) ~= "nil" and C_ClassColor and C_ClassColor.GetClassColor then
        -- A secret class gives a color that can count as secret itself. A text still
        -- takes its numbers, so they go on whole; only a refused read stays white.
        local ok, r, g, b = pcall(classRGB, class)
        if ok and type(r) ~= "nil" then
            fs:SetTextColor(r, g, b)
            return
        end
    end
    Style.InkText(fs, "VALUE")
end

-- The first answer of a read the game may refuse, or nil.
local function read(fn, unit)
    if type(fn) ~= "function" or type(unit) ~= "string" then return nil end
    local ok, v = pcall(fn, unit)
    if ok then return v end
    return nil
end

-- Writes who unit's cast is aimed at into fs, empty for a spell with no one
-- target. color { r, g, b } in place of the class color.
function CT.Write(fs, unit, color)
    local name = read(UnitSpellTargetName, unit)
    if type(name) == "nil" then name = "" end
    fs:SetText(name)
    if color then DUI.Palette.Paint(fs, "SetTextColor", color, 1)
    else paintClass(fs, read(UnitSpellTargetClass, unit)) end
end

-- A sample's plain name and class.
function CT.Sample(fs, name, class, color)
    fs:SetText(name)
    if color then DUI.Palette.Paint(fs, "SetTextColor", color, 1)
    else fs:SetTextColor(Style.ClassTextColor(class)) end
end

-- Whether unit's cast is aimed at you: secret, or nil when the game can't say.
function CT.AtYou(unit) return read(PlayerIsSpellTarget, unit) end

-- Shows on (a region or frame) while the cast is aimed at you, and off (or nil)
-- while it isn't.
function CT.Swap(on, off, unit)
    local you = CT.AtYou(unit)
    if type(you) == "nil" then
        on:SetAlpha(0)
        if off then off:SetAlpha(1) end
        return
    end
    on:SetAlphaFromBoolean(you, 1, 0)
    if off then off:SetAlphaFromBoolean(you, 0, 1) end
end
