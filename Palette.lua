-- The palette: every built-in color Daylight UI paints with, by name, so a theme
-- can replace any of them. Each file that owns a color table registers it here
-- (Palette.Role). A theme's colors live in General `palette` ({ [id] = { r, g, b, a? } });
-- Apply writes them into the registered tables themselves, so every place that
-- keeps a reference to one (`local LABEL = Style.INK.LABEL`) sees the change.
-- An empty palette is Daylight UI's own colors.

local _, DUI = ...
local L = DUI.L

local Palette = {}
DUI.Palette = Palette

local roles, order = {}, {}
-- Each table once: a second name for the same table (the options window's text
-- color is Style.INK.TEXT itself) would write it twice, the second time back
-- to the built-in color.
local owned = {}
-- Bumped on every apply that changed something, for caches keyed on colors.
Palette.gen = 0

-- Registers tbl ({ r, g, b, a? }) under id. Its values at this moment are the
-- built-in ones the palette goes back to. A second call with the same id is
-- ignored, so a file reloaded by the fake game can't change the snapshot.
function Palette.Role(id, tbl, label)
    if type(id) ~= "string" or type(tbl) ~= "table" or type(tbl[1]) ~= "number" then return false end
    if roles[id] or owned[tbl] then return false end
    owned[tbl] = id
    roles[id] = { tbl = tbl, base = { tbl[1], tbl[2], tbl[3], tbl[4] }, label = label }
    order[#order + 1] = id
    return true
end

-- Registers every { r, g, b } in a table of colors as prefix .. "." .. key.
function Palette.Roles(prefix, colors)
    for k, c in pairs(colors) do
        if type(c) == "table" and type(c[1]) == "number" then Palette.Role(prefix .. "." .. k, c) end
    end
end

-- Replaces built-in colors for this session ({ [id] = { r, g, b } }; the Classic
-- theme): what an empty palette shows and a theme's palette lies over.
function Palette.SetBase(colors)
    for id, c in pairs(colors) do
        local role = roles[id]
        if role then role.base = { c[1], c[2], c[3], c[4] or role.base[4] } end
    end
end

function Palette.Known(id) return roles[id] ~= nil end

-- Every role, in the order they were registered: { id, label, color } with the
-- built-in color (a copy).
function Palette.List()
    local out = {}
    for _, id in ipairs(order) do
        local b = roles[id].base
        out[#out + 1] = { id = id, label = roles[id].label, color = { b[1], b[2], b[3], b[4] } }
    end
    return out
end

-- A color a palette may hold: three or four numbers from 0 to 1.
function Palette.Valid(c)
    if type(c) ~= "table" then return false end
    for i = 1, 3 do
        local v = c[i]
        if type(v) ~= "number" or v < 0 or v > 1 then return false end
    end
    return c[4] == nil or (type(c[4]) == "number" and c[4] >= 0 and c[4] <= 1)
end

local function write(t, r, g, b, a)
    if t[1] == r and t[2] == g and t[3] == b and t[4] == a then return false end
    t[1], t[2], t[3], t[4] = r, g, b, a
    return true
end

-- Puts every role back to its built-in color, then writes the player's palette
-- over it. Called before each repaint and when settings first load.
function Palette.Apply()
    local pal = DUI.DB and DUI.DB.sv and DUI:Get("general", "palette")
    if type(pal) ~= "table" then pal = {} end
    local changed = false
    for _, id in ipairs(order) do
        local role = roles[id]
        local b, c = role.base, pal[id]
        if Palette.Valid(c) then
            -- A color without its own alpha keeps the built-in one.
            local a = c[4]
            if a == nil then a = b[4] end
            if write(role.tbl, c[1], c[2], c[3], a) then changed = true end
        elseif write(role.tbl, b[1], b[2], b[3], b[4]) then
            changed = true
        end
    end
    if changed then
        Palette.gen = Palette.gen + 1
        DUI.Fire("PaletteChanged")
    end
    return changed
end

-- ---------------------------------------------------------------------
-- Colors set once when something is made: a font string's color, a texture's.
-- Painted through here, they're painted again when the palette changes.
-- ---------------------------------------------------------------------

local painted = setmetatable({}, { __mode = "k" })
-- How to read back what each setter wrote. SetColorTexture has no getter.
local GETTER = { SetTextColor = "GetTextColor", SetVertexColor = "GetVertexColor" }

local function same(a, b) return type(a) == "number" and math.abs(a - b) < 0.002 end

-- Calls obj[method](obj, r, g, b, a) with tbl's color, now. When tbl is a
-- palette role, it's painted again after each palette change, unless something
-- else has given obj another color since (a hover, a picked row): that one stays.
-- alpha (optional) overrides tbl's own.
function Palette.Paint(obj, method, tbl, alpha)
    if type(obj) ~= "table" or type(tbl) ~= "table" then return end
    local fn = obj[method]
    if type(fn) ~= "function" then return end
    -- type() rather than `or`: in a fight the alpha may be a secret value.
    local a = alpha
    if type(a) == "nil" then a = tbl[4] end
    if type(a) == "nil" then a = 1 end
    fn(obj, tbl[1], tbl[2], tbl[3], a)
    local list = painted[obj]
    -- A secret alpha (a fight's) is never kept: it couldn't be painted again out of it.
    if not owned[tbl] or (issecretvalue and issecretvalue(a)) then
        if list then list[method] = nil end
        return
    end
    if not list then list = {}; painted[obj] = list end
    -- Kept up in place: some of these are painted often.
    local p = list[method]
    if not p then p = {}; list[method] = p end
    p[1], p[2], p[3], p[4], p[5] = tbl, alpha, tbl[1], tbl[2], tbl[3]
end

-- Whether obj still shows the color Paint last gave it.
local function untouched(obj, method, p)
    local get = GETTER[method] and obj[GETTER[method]]
    if type(get) ~= "function" then return true end
    -- Daylight UI's own pieces: the read can't fail, but text showing a secret
    -- reads its color back secret too.
    local r, g, b = get(obj)
    if issecretvalue and issecretvalue(r) then return false end
    return same(r, p[3]) and same(g, p[4]) and same(b, p[5])
end

local function repaintTracked()
    for obj, list in pairs(painted) do
        for method, p in pairs(list) do
            local fn = obj[method]
            if type(fn) ~= "function" or not untouched(obj, method, p) then
                list[method] = nil
            else
                local t = p[1]
                local a = p[2]
                if type(a) == "nil" then a = t[4] end
                if type(a) == "nil" then a = 1 end
                DUI.SafeCall(fn, obj, t[1], t[2], t[3], a)
                p[3], p[4], p[5] = t[1], t[2], t[3]
            end
        end
    end
end
-- Texts on the client's aura buttons are among these, and while auras are hidden
-- those refuse even a read of their color, which would stop the repaint halfway.
DUI.On("PaletteChanged", function() DUI.AfterRestrictions(repaintTracked, "palette:painted") end)

-- Style's own colors (Style.lua loads first).
local Style = DUI.Style
Palette.Role("border", Style.BORDER, L["Frame border"])
Palette.Role("band", Style.BAND, L["Frame band"])
Palette.Role("bandLit", Style.BAND_LIT, L["Frame band, lit edge"])
Palette.Role("background", Style.BACKGROUND, L["Frame background"])
Palette.Role("neutral", Style.NEUTRAL, L["Neutral lines"])
Palette.Role("accent", Style.ACCENT, L["Daylight accent"])
for _, k in ipairs({ "TITLE", "VALUE", "TEXT", "LABEL", "OFF", "GOOD", "WARN", "BAD", "DAMAGE", "MONEY" }) do
    Palette.Role("ink." .. k:lower(), Style.INK[k])
end
Palette.Roles("reaction", Style.REACTION)
if DUI.IS_RETAIL then Palette.Roles("spec", Style.SPEC_COLORS) end
Palette.Roles("cast", Style.CAST)
-- The shared ones first, so each always gets the same name.
Palette.Role("tooltip.melee", Style.STAT_COLORS.Strength)
Palette.Role("tooltip.caster", Style.STAT_COLORS["Spell Power"])
Palette.Role("tooltip.defense", Style.STAT_COLORS.Defense)
Palette.Role("tooltip.stat.Crit", Style.STAT_COLORS.Crit)
Palette.Role("tooltip.stat.Attack Speed", Style.STAT_COLORS["Attack Speed"])
Palette.Roles("tooltip.stat", Style.STAT_COLORS)
Palette.Role("power.mana", Style.POWER.MANA)
Palette.Role("power.fallback", Style.POWER_FALLBACK)
