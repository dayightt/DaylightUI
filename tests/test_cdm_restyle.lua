local stub = require("stub")
local CW = require("cdmworld")

-- The layout pass runs on every aura change in a fight (constant in a raid). What
-- a piece looks like only changes with the layout, the action bars' look or
-- General's style, so a pass with nothing of those moved sets no fonts, and a game
-- item the layout never held is left alone. Against the game's own viewers
-- (tests/cdmworld.lua).

local SHOUT, REND, BLOCK, RAGE, WALL = 6673, 772, 2565, 2687, 871
local ESSENTIAL, BUFFS = 0, 2

local function world(opts)
    opts = opts or {}
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        CW.Install({ with = SHOUT, known = { SHOUT, REND, BLOCK, RAGE, WALL },
                     showAll = opts.hidden ~= true, shown = opts.shown, bars = opts.bars })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    return DUI, stub.actionbars
end

local function pass(AB) AB.CdmData.Changed(); AB.CdmRows.Refresh(); stub.RunTimers() end

-- Counts SetFont on every count text of the item.
local function countFonts(item)
    local n = { 0 }
    local list = {}
    if type(item.ChargeCount) == "table" and item.ChargeCount.Current then list[#list + 1] = item.ChargeCount.Current end
    if type(item.Applications) == "table" and item.Applications.Applications then list[#list + 1] = item.Applications.Applications end
    for _, fs in ipairs(list) do
        local orig = fs.SetFont
        fs.SetFont = function(...) n[1] = n[1] + 1; return orig(...) end
    end
    return n, list
end

-- Counts layout passes.
local function countPasses(R)
    local n = { 0 }
    local orig = R.Update
    R.Update = function(...) n[1] = n[1] + 1; return orig(...) end
    return n
end

-- Shield Wall's buff coming and going, the way the client tells it.
local function buffs(times)
    for _ = 1, times do
        CW.Aura("player", WALL); stub.RunTimers()
        CW.Unaura("player", WALL); stub.RunTimers()
    end
end

T.test("cdm restyle: aura changes with the same layout set no icon fonts; a look change still does", function()
    local DUI, AB = world()
    local D, R = AB.CdmData, AB.CdmRows
    local id = CW.ID(REND, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    pass(AB)
    local item = CW.Item(id)
    T.eq(R.DrawnBy(id), "game", "the game's icon is held")
    local fonts, texts = countFonts(item)
    T.truthy(#texts > 0, "the icon has a count text")
    local passes = countPasses(R)
    buffs(5)
    T.truthy(passes[1] >= 5, "each buff change ran a pass (" .. passes[1] .. ")")
    T.eq(fonts[1], 0, "and none of them set a font again")
    -- The piece's count size changes: dressed again, at the new size.
    T.truthy(D.SetLook(set, id, "countSize", 15))
    pass(AB)
    T.truthy(fonts[1] > 0, "a look change sets the font")
    T.eq(select(2, texts[1]:GetFont()), 15, "at the new size")
    -- General's style changes (font, outline...): dressed again too.
    fonts[1] = 0
    DUI.Fire("StyleChanged"); stub.RunTimers()
    T.truthy(fonts[1] > 0, "a style change sets the font")
    T.eq(select(2, texts[1]:GetFont()), 15, "still at the piece's size")
    fonts[1] = 0
    buffs(3)
    T.eq(fonts[1], 0, "then quiet again")
    -- Let go: back to the action bars' look, and dressed in full when placed again.
    D.RemovePiece(set, id); pass(AB)
    T.isnil(AB.Cooldowns.TextOf(item), "let go")
    fonts[1] = 0
    D.AddPiece(set, id, "icon", 0, 0)
    T.truthy(D.SetLook(set, id, "countSize", 13))
    pass(AB)
    T.truthy(fonts[1] > 0, "placed again: dressed again")
    T.eq(select(2, texts[1]:GetFont()), 13)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm restyle: a game buff bar the layout doesn't hold is left alone on each aura change", function()
    local wallBar = 199613
    local DUI, AB = world({ bars = { wallBar } })
    local D, R, Fx = AB.CdmData, AB.CdmRows, AB.CdmEffects
    local set = D.Current()
    D.AddPiece(set, CW.ID(REND, ESSENTIAL), "icon", 0, 0)
    pass(AB)
    CW.Aura("player", WALL); stub.RunTimers()
    local item, v = CW.Item(wallBar)
    T.eq(v, _G.BuffBarCooldownViewer, "Shield Wall's bar is in the game's bar row")
    local cleared = 0
    local orig = Fx.Clear
    Fx.Clear = function(it, ...) if it == item then cleared = cleared + 1 end; return orig(it, ...) end
    local passes = countPasses(R)
    CW.Unaura("player", WALL); stub.RunTimers()
    buffs(4)
    Fx.Clear = orig
    T.truthy(passes[1] >= 4, "the bar's buff ran passes (" .. passes[1] .. ")")
    T.eq(cleared, 0, "never held, so nothing to undo on it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's layout pass hands its pooled items out again, not always for the same
-- spell. A bar held in a block that comes back for a spell no piece holds takes
-- the game's look at once, not the block's it left.
T.test("cdm restyle: a held bar the game hands to another spell drops its block's look", function()
    local a, b = CW.ID(REND, BUFFS), CW.ID(WALL, BUFFS)
    local DUI, AB = world({ hidden = true, bars = { a, b } })
    local D, R = AB.CdmData, AB.CdmRows
    CW.Aura("player", WALL); CW.Aura("target", REND, { harmful = true, duration = 30 }); stub.RunTimers()
    local first, second = CW.Item(a), CW.Item(b)
    T.truthy(first and second, "both bars are out")
    -- Hold whichever comes first in the row.
    local held, other = a, b
    if first.layoutIndex ~= 1 then held, other = b, a end
    local item = CW.Item(held)
    local set = D.Current()
    D.AddPiece(set, held, "bar", 0, 0)
    -- Its buff alone, so the game's bar is what draws it.
    set.pieces[held].track = "buff"
    T.truthy(D.SetLook(set, held, "icon", false))
    pass(AB)
    T.eq(R.DrawnBy(held), "game", "drawn by the game's bar")
    T.truthy(R.Owns(item), "held")
    local icon = AB.Cooldowns.IconOf(item)
    local host = select(2, AB.Cooldowns.IconOf(item))
    T.eq(host:GetAlpha(), 0, "its block hides the bar's icon")
    -- The held spell's row goes out of the layout: the game lays the row out again
    -- and the first item now shows the other spell.
    CW.layout[held] = nil
    CW.Layout("BuffBarCooldownViewer"); stub.RunTimers()
    T.eq(CW.Item(other), item, "the same item, now for the other spell")
    T.falsy(R.Owns(item), "no piece holds that one")
    T.eq(host:GetAlpha(), 1, "back in the game's look, icon and all")
    T.truthy(icon ~= nil)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
