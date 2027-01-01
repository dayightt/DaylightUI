local stub = require("stub")
local CW = require("cdmworld")

-- The Cooldown Manager against the game's own code. The viewers and items here
-- are Blizzard's (tests/cdmworld.lua), a warrior's rows from the game's data, so
-- these tests see the game's real rules where tests/test_cdm.lua has hand-made
-- viewers. Each case runs for a piece placed as an icon and as a bar.

local SHOUT, REND, BLOCK, RAGE, RAGE_BUFF, CLAP, WALL = 6673, 772, 2565, 2687, 29131, 6343, 871
local ESSENTIAL, UTILITY, BUFFS = 0, 1, 2

local function world(opts)
    opts = opts or {}
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        CW.Install({ with = SHOUT, known = opts.known or { SHOUT, REND, BLOCK, RAGE, CLAP, WALL },
                     showAll = opts.hidden ~= true, shown = opts.shown, bars = opts.bars })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    return DUI, AB, AB.CdmData, AB.CdmRows, AB.CdmEffects
end

local function pass(AB) AB.CdmData.Changed(); AB.CdmRows.Refresh(); stub.RunTimers() end
local function pieceFrame(id) return _G["DaylightUICdmPiece1_" .. id] end
local function held(item, id)
    local _, rel = item:GetPoint(1)
    return rel == pieceFrame(id)
end

T.test("cdm game: the viewers are the game's own, one item per known row the layout shows", function()
    world({ hidden = true, known = { SHOUT, REND, RAGE } })
    T.truthy(CW.Item(CW.ID(REND, ESSENTIAL)), "Rend's cooldown icon")
    T.truthy(CW.Item(CW.ID(RAGE, UTILITY)), "Bloodrage's")
    T.isnil(CW.Item(CW.ID(BLOCK, UTILITY)), "a spell not learned gets none")
    -- Every buff is hidden by default on WoW: Forever, so the game makes no item
    -- for one until the layout shows it.
    T.isnil(CW.Item(CW.ID(REND, BUFFS)), "a buff the game hides by default gets none")
    world({ hidden = true, known = { SHOUT, REND, RAGE }, shown = { CW.ID(REND, BUFFS) } })
    local item, viewer = CW.Item(CW.ID(REND, BUFFS))
    T.truthy(item, "switched on in the layout, it has one")
    T.eq(viewer, _G.BuffIconCooldownViewer)
    T.eq(item:GetWidth(), 40, "the buff icon template's size")
    T.eq(CW.Item(CW.ID(REND, ESSENTIAL)):GetWidth(), 50, "the Essential one's")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's buff item is active only while its aura is up. A row hides its
-- inactive items unless Edit Mode's "Hide when inactive" is off, and then it
-- shows them all the time: only isActive says whether the buff is up.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a buff item goes active and inactive, hidden or shown while down (" .. shape .. ")", function()
    local id
    local DUI, AB, D, R, Fx = world({ bars = shape == "bar" and { 199613 } or nil })
    id = CW.ID(WALL, BUFFS)
    local viewer = shape == "bar" and "BuffBarCooldownViewer" or "BuffIconCooldownViewer"
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    -- Shield Wall has a cooldown too, so left unset it shows both and Daylight UI
    -- draws it. Picked "Buff only", the game's buff item is the drawer.
    set.pieces[id].track = "buff"
    pass(AB)
    local item, v = CW.Item(id)
    T.eq(v, _G[viewer], "the game's " .. shape .. " row holds it")
    T.eq(R.DrawnBy(id), "game", "drawn by the game's item")
    T.falsy(item.isActive, "down: not active")
    T.falsy(item:IsShown(), "and hidden, the row hides inactive items")
    CW.Aura("player", WALL); stub.RunTimers()
    T.truthy(item.isActive, "the buff lands: active")
    T.truthy(item:IsShown(), "and shown")
    T.truthy(held(item, id), "in Daylight UI's piece")
    T.eq(item:GetAlpha(), 1)
    CW.Unaura("player", WALL); stub.RunTimers()
    T.falsy(item.isActive, "it ends: inactive")
    T.falsy(item:IsShown(), "and hidden again")
    -- Edit Mode's "Hide when inactive" off, which lays the row out again.
    CW.Setting(viewer, "HideWhenInactive", 0); stub.RunTimers()
    T.truthy(D.SetSpellValue(set, id, "missingGlow", true))
    pass(AB)
    item = CW.Item(id)
    T.truthy(item:IsShown(), "the row shows inactive items now")
    T.falsy(item.isActive, "shown, and still not active")
    T.truthy(held(item, id), "claimed back after the game's layout pass")
    stub.EnterCombat(); stub.RunTimers()
    T.truthy(Fx.GlowShown(item), "down in a fight: the missing glow, off the item's own word")
    CW.Aura("player", WALL); stub.RunTimers()
    T.truthy(item.isActive)
    T.falsy(Fx.GlowShown(item), "up in a fight, with no cast of yours: the glow goes")
    CW.Unaura("player", WALL); stub.RunTimers()
    T.truthy(item:IsShown(), "down again, still shown")
    T.truthy(Fx.GlowShown(item), "and glowing")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- A cooldown icon shows its spell's aura while it's up and marks that with
-- wasSetFromAura (Rend on your target). Held as it is, or out of sight under
-- Daylight UI's bar, the mark is the word on whether the debuff is up.
T.test("cdm game: a cooldown icon marks its aura and lets it go, as an icon and under a bar", function()
    local DUI, AB, D, R, Fx = world()
    local id = CW.ID(REND, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    T.truthy(D.SetSpellValue(set, id, "upGlow", true))
    for _, shape in ipairs({ "icon", "bar" }) do
        if shape == "bar" then D.SetShape(set, id, "bar") end
        pass(AB)
        local item = CW.Item(id)
        local lit = shape == "bar" and AB.CdmBars.AuraFrame(id) or item
        T.eq(R.DrawnBy(id), shape == "bar" and "aura bar" or "game", shape .. ": who draws it")
        T.falsy(item.wasSetFromAura, shape .. ": no debuff, no mark")
        T.falsy(Fx.GlowShown(lit), shape .. ": no glow")
        stub.EnterCombat()
        CW.Aura("target", REND, { harmful = true, duration = 9 }); stub.RunTimers()
        T.truthy(item.wasSetFromAura, shape .. ": the debuff lands, the icon marks it")
        T.truthy(issecretvalue(item.auraInstanceID), shape .. ": which aura it is stays secret in a fight")
        T.truthy(Fx.GlowShown(lit), shape .. ": Buff up glows")
        CW.Unaura("target", REND); stub.RunTimers()
        T.falsy(item.wasSetFromAura, shape .. ": it ends, the mark goes")
        T.falsy(Fx.GlowShown(lit), shape .. ": and the glow")
        stub.LeaveCombat()
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game lays a row out again whenever its settings, Edit Mode or a full aura
-- update say so: every item goes back to the pool (hidden, its points cleared,
-- its cooldown forgotten) and is taken out again, not always for the same spell.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: the game's layout pass lets held items go and Daylight UI claims them back (" .. shape .. ")", function()
    local DUI, AB, D, R = world({ bars = shape == "bar" and { 199656, 199613 } or nil })
    local ids = shape == "bar" and { CW.ID(REND, BUFFS) } or { CW.ID(REND, ESSENTIAL) }
    local viewer = shape == "bar" and "BuffBarCooldownViewer" or "EssentialCooldownViewer"
    local set = D.Current()
    D.AddPiece(set, ids[1], shape, 0, 0)
    CW.Setting(viewer, "HideWhenInactive", 0)
    pass(AB)
    local first = CW.Item(ids[1])
    T.eq(R.DrawnBy(ids[1]), "game")
    T.truthy(held(first, ids[1]), "held in its piece")
    local laid = 0
    hooksecurefunc(_G[viewer], "RefreshLayout", function() laid = laid + 1 end)
    for _, why in ipairs({ "a full aura update", "its settings changing", "a full aura update in a fight" }) do
        if why == "a full aura update in a fight" then stub.EnterCombat() end
        local before = laid
        if why == "its settings changing" then
            CW.Run(function() EventRegistry:TriggerEvent("CooldownViewerSettings.OnDataChanged") end)
            CW.Layout(viewer)
        else
            stub.FireEvent("UNIT_AURA", "player", { isFullUpdate = true })
        end
        T.truthy(laid > before, why .. ": the game laid the row out")
        local item = CW.Item(ids[1])
        T.truthy(item, why .. ": the spell has an item again")
        stub.RunTimers()
        item = CW.Item(ids[1])
        T.truthy(held(item, ids[1]), why .. ": claimed back into its piece")
        T.truthy(R.Owns(item), why .. ": and owned")
        for _, name in ipairs(CW.NAMES) do
            for other in _G[name].itemFramePool:EnumerateActive() do
                if other ~= item then
                    T.falsy(held(other, ids[1]), why .. ": no other item is left in that piece")
                end
            end
        end
    end
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The game makes its items click-through, with a tooltip only while Edit Mode's
-- "Show tooltips" is on (CooldownViewerItemMixin:SetTooltipsShown). An item Daylight
-- UI holds, or hides and shows again, keeps that.
T.test("cdm game: a held game item takes no clicks and shows its tooltip by Show tooltips", function()
    local DUI, AB, D, R = world()
    local id = CW.ID(REND, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    pass(AB)
    local item = CW.Item(id)
    T.eq(R.DrawnBy(id), "game")
    T.truthy(held(item, id), "held in its piece")
    T.eq(item:IsMouseClickEnabled(), false, "held: a click goes through to the world")
    T.eq(item:IsMouseMotionEnabled(), true, "Show tooltips on: the hover shows the tooltip")
    CW.Setting("EssentialCooldownViewer", "ShowTooltips", 0); stub.RunTimers()
    item = CW.Item(id)
    T.eq(item:IsMouseClickEnabled(), false)
    T.eq(item:IsMouseMotionEnabled(), false, "Show tooltips off: no tooltip")
    -- Hidden on cooldown, then shown again when ready.
    set.pieces[id].onCd = "hide"
    pass(AB)
    CW.Cooldown(REND, 5); stub.RunTimers()
    T.eq(item:GetAlpha(), 0, "on cooldown: hidden")
    T.eq(item:IsMouseMotionEnabled(), false, "no tooltip over the gap")
    CW.Setting("EssentialCooldownViewer", "ShowTooltips", 1); stub.RunTimers()
    item = CW.Item(id)
    CW.Cooldown(REND, nil); stub.RunTimers()
    T.eq(item:GetAlpha(), 1, "ready: shown")
    T.eq(item:IsMouseClickEnabled(), false, "shown again: still click-through")
    T.eq(item:IsMouseMotionEnabled(), true, "and its tooltip back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The viewers keep which item shows which aura in a table the client refuses
-- to tainted code. A layout pass run by an addon dies on it and leaves the
-- viewer broken, which is why Daylight UI never calls the game's Cooldown
-- Manager code.
T.test("cdm game: a layout pass run from addon code dies on the game's secure aura table", function()
    local DUI, AB, D = world()
    local id = CW.ID(REND, ESSENTIAL)
    D.AddPiece(D.Current(), id, "icon", 0, 0)
    pass(AB)
    CW.Aura("target", REND, { harmful = true })
    local ok, err = pcall(function() _G.EssentialCooldownViewer:RefreshLayout() end)
    T.falsy(ok, "refused")
    T.truthy(string.find(tostring(err), "cannot be accessed while tainted", 1, true), tostring(err))
    T.eq(#stub.errors, 0, "and nothing of Daylight UI's ran it: " .. tostring(stub.errors[1]))
end)

-- Hide (Buff up), a buff sound and Glow to recast work on the game's item where
-- it is: no option moves a spell to another drawer.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Hide (Buff up), a buff sound and Glow to recast on a held game item (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = world({ bars = shape == "bar" and { 199656 } or nil })
    -- As an icon, Rend's cooldown icon (it marks the debuff). As a bar, Rend's
    -- buff entry moved to Tracked Bars (it is active while the debuff is up).
    local id = shape == "bar" and CW.ID(REND, BUFFS) or CW.ID(REND, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    pass(AB)
    local got = {}
    local alert = DUI.Sound.Alert
    DUI.Sound.Alert = function(key) got[#got + 1] = key; alert(key) end
    local function item() return CW.Item(id) end
    T.eq(R.DrawnBy(id), "game", "left unset, the game's item")
    for _, o in ipairs({ { "hideActive", true }, { "upGlow", true }, { "clipGlow", true },
        { "buffSound", "dui:done" }, { "buffEndSound", "dui:done" } }) do
        T.truthy(D.SetSpellValue(set, id, o[1], o[2]))
        pass(AB)
        T.eq(R.DrawnBy(id), "game", o[1] .. " leaves it the game's")
        T.isnil(AB.CdmAuras.Frame(id), o[1] .. " makes no holder of Daylight UI's")
    end
    T.isnil(set.pieces[id].track, "and nothing was picked for the player")
    D.SetSpellValue(set, id, "upGlow", false)
    D.SetSpellValue(set, id, "clipGlow", false)
    D.SetSpellValue(set, id, "buffEndSound", "none")
    pass(AB)
    -- Hide (Buff up), in a fight, with no cast of yours.
    stub.EnterCombat(); stub.RunTimers()
    stub.Advance(5)
    local heard = #got
    CW.Aura("target", REND, { harmful = true, duration = 9 }); stub.RunTimers()
    T.eq(item():GetAlpha(), 0, "hidden while the debuff is up")
    T.eq(#got, heard + 1, "and its sound played as it landed")
    CW.Unaura("target", REND); stub.RunTimers()
    if shape == "icon" then T.eq(item():GetAlpha(), 1, "back as it ends") end
    -- Glow to recast, timed from your own cast (Rend lasts 9 s by the game's data).
    D.SetSpellValue(set, id, "hideActive", false)
    D.SetSpellValue(set, id, "clipGlow", true)
    pass(AB)
    T.eq(R.DrawnBy(id), "game", "still the game's")
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", REND)
    CW.Aura("target", REND, { harmful = true, duration = 9 }); stub.RunTimers()
    T.falsy(Fx.GlowShown(item()), "9 s left, no glow yet")
    stub.Advance(7); stub.RunTimers()
    T.falsy(Fx.GlowShown(item()), "2 s left: a cast now would still clip it")
    -- Rend is instant, so the next cast lands when the global cooldown lets it.
    -- Another spell at 8 s keeps you busy until after the debuff has run out.
    stub.Advance(1)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", CLAP); stub.RunTimers(); stub.RunTimers()
    T.truthy(Fx.GlowShown(item()), "glows when a cast would land as it ends")
    CW.Unaura("target", REND); stub.RunTimers()
    T.falsy(Fx.GlowShown(item()), "gone once the game's item says it ended")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The game's icon shows any aura of yours whose spell is the row's own, or one
-- of its linked spells, unless the row is flagged HideAura
-- (CooldownViewerItemDataMixin:GetAssociatedAuraSpellPriority, CanUseAuraForDisplay).
-- Bloodrage's own spell puts no aura on you, its buff is a linked spell, and the
-- icon still shows it. CdmAuras.Follows must say what the icon really does, for
-- every class's cooldown rows. Rows whose spell makes a totem, trap or summon are
-- left out: their auras aren't cast by you, and whether the client counts them as
-- yours isn't something the fake game knows.
T.test("cdm game: Follows says what the game's cooldown icon shows, for every class's rows", function()
    local count = {}
    for _, r in ipairs(CW.Catalogue()) do count[r.set] = (count[r.set] or 0) + 1 end
    local wrong, checked = {}, 0
    for set, n in pairs(count) do
        if n >= 20 then
            local known = {}
            for _, r in ipairs(CW.Catalogue()) do
                if r.set == set then known[#known + 1] = r.spell end
            end
            stub.neverSecretAuras = {}
            stub.Load({ actionbars = true, before = function()
                stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true },
                                target = { name = "Boar", reaction = 2 } })
                CW.Install({ set = set, known = known, showAll = true })
            end })
            stub.RunTimers()
            local A = stub.actionbars.CdmAuras
            for id, r in pairs(CW.rows) do
                local item = (r.category == ESSENTIAL or r.category == UTILITY) and not r.summons and CW.Item(id)
                if item then
                    local auras = {}
                    if r.aura then auras[#auras + 1] = r.spell end
                    for _, sid in ipairs(r.linkAuras) do auras[#auras + 1] = sid end
                    local lights = false
                    for _, sid in ipairs(auras) do
                        for _, unit in ipairs({ "player", "target" }) do
                            CW.Aura(unit, sid, { harmful = unit == "target" })
                            lights = lights or item.wasSetFromAura == true
                            CW.Unaura(unit, sid)
                        end
                    end
                    checked = checked + 1
                    if A.Follows(id) ~= lights then
                        wrong[#wrong + 1] = r.name .. " (" .. id .. "): the icon " .. (lights and "shows" or "never shows")
                            .. " an aura, Follows says " .. tostring(A.Follows(id))
                    end
                end
            end
            T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        end
    end
    table.sort(wrong)
    T.truthy(checked > 100, "rows checked: " .. checked)
    T.eq(#wrong, 0, #wrong .. " of " .. checked .. " rows: " .. table.concat(wrong, "; "))
end)

-- Picked "Cooldown", Bloodrage shows its cooldown and nothing else. The game's own
-- icon shows the buff's time first, so it can't be the drawer for that pick.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a Cooldown pick isn't left to a game icon that shows the buff (" .. shape .. ")", function()
    local DUI, AB, D, R = world()
    local id = CW.ID(RAGE, UTILITY)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].track = "cooldown"
    pass(AB)
    CW.Cooldown(RAGE, 60)
    CW.Aura("player", RAGE_BUFF, { duration = 10 }); stub.RunTimers()
    local item = CW.Item(id)
    T.truthy(item.wasSetFromAura, "the game's icon is showing the buff")
    T.eq(R.DrawnBy(id), shape == "bar" and "cooldown bar" or "own icon", "so Daylight UI draws the cooldown alone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- Left unset, Bloodrage stays the game's icon, and since that icon marks the buff
-- itself, its Buff up options work without the game having a buff item for it
-- (hidden by default, so there is none until the layout shows it).
T.test("cdm game: a cooldown icon that shows a linked buff answers for it, as an icon and under a bar", function()
    local DUI, AB, D, R, Fx = world({ hidden = true })
    local id = CW.ID(RAGE, UTILITY)
    T.isnil(CW.Item(CW.ID(RAGE, BUFFS)), "the game has no buff item for it")
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    T.truthy(D.SetSpellValue(set, id, "upGlow", true))
    for _, shape in ipairs({ "icon", "bar" }) do
        if shape == "bar" then D.SetShape(set, id, "bar") end
        pass(AB)
        local item = CW.Item(id)
        local lit = shape == "bar" and AB.CdmBars.AuraFrame(id) or item
        T.truthy(lit, shape .. ": something shows the buff")
        T.truthy(R.Tracked(id) ~= false, shape .. ": its state is known")
        stub.EnterCombat()
        CW.Aura("player", RAGE_BUFF, { duration = 10 }); stub.RunTimers()
        T.truthy(Fx.GlowShown(lit), shape .. ": the buff lands in a fight, Buff up glows")
        CW.Unaura("player", RAGE_BUFF); stub.RunTimers()
        T.falsy(Fx.GlowShown(lit), shape .. ": it ends, the glow goes")
        stub.LeaveCombat()
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A layout saved before Bloodrage's icon was known to show its buff read the
-- spell as a plain cooldown. As an icon that was the game's own icon, and it
-- still is. As a bar it was a cooldown bar, and it stays one: the old reading is
-- written down as the player's pick, once.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: an older layout keeps what Bloodrage showed (" .. shape .. ")", function()
    local DUI, AB, D, R = world()
    local id = CW.ID(RAGE, UTILITY)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.tracksKept = nil
    pass(AB)
    T.truthy(set.tracksKept, "looked at once")
    if shape == "bar" then
        T.eq(set.pieces[id].track, "cooldown", "the cooldown bar it was: kept as its pick")
        T.eq(R.DrawnBy(id), "cooldown bar")
    else
        T.isnil(set.pieces[id].track, "the game's icon then and now: left alone")
        T.eq(R.DrawnBy(id), "game")
    end
    -- A layout made after that takes the new reading.
    local rend = CW.ID(REND, ESSENTIAL)
    D.AddPiece(set, rend, shape, 60, 0)
    pass(AB)
    T.isnil(set.pieces[rend].track)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- An update from 1.9.6 must leave a layout looking as it did. These cases come
-- from running 1.9.6's Cooldown Manager and today's side by side on the game's
-- own items: an unset piece with a Hide, a sound or Glow to recast on it, or a
-- cooldown 1.9.6 remembered for a spell that has none, drew something today's
-- rules don't, unless the old reading is written down as the player's pick.
local MS, CHARGE = 12294, 100

-- A layout from before: its pieces placed, nothing looked at yet.
local function oldLayout(D, pieces)
    local set = D.Current()
    for i, p in ipairs(pieces) do
        D.AddPiece(set, p.id, p.shape or "icon", (i - 1) * 60, 0)
        for k, v in pairs(p.opts or {}) do set.pieces[p.id][k] = v end
    end
    set.tracksKept = nil
    return set
end

-- Rend's debuff as a bar. 1.9.6 drew an option on it (Hide, a buff sound, Glow to
-- recast) or a remembered cooldown with Daylight UI's bar showing the debuff and,
-- while it's down, a cooldown bar under it (a full one: Rend has no cooldown).
-- Beside it, an icon whose game icon shows its own aura looked the same either way.
-- Which warrior spell that is moves with the game's data (Thunder Clap's icon
-- stopped showing its debuff in a hotfix), so it's picked from the catalogue.
local function showsOwnAura()
    local set = CW.SetWith(REND)
    for _, r in ipairs(CW.Catalogue()) do
        if r.set == set and r.category == ESSENTIAL and r.aura and r.spell ~= REND and r.flags % 2 == 0 then
            return r.spell
        end
    end
end

for _, case in ipairs({ { "hideActive", true }, { "buffSound", "dui:done" }, { "buffEndSound", "dui:done" },
                         { "clipGlow", true }, { "remembered cooldown" } }) do
T.test("cdm game: an older Rend bar with " .. case[1] .. " keeps the cooldown bar under its debuff", function()
    local other = showsOwnAura()
    T.truthy(other ~= nil, "a warrior cooldown whose icon shows its own aura")
    local DUI, AB, D, R = world({ known = { SHOUT, REND, BLOCK, RAGE, CLAP, WALL, other } })
    local icon, bar, beside = CW.ID(REND, ESSENTIAL), CW.ID(REND, BUFFS), CW.ID(other, ESSENTIAL)
    local opts = case[2] ~= nil and { [case[1]] = case[2] } or nil
    if not opts then DUI.DB.Character().cdmCooldowns = { [REND] = true } end
    local set = oldLayout(D, { { id = icon, shape = "bar", opts = opts }, { id = beside, shape = "icon", opts = opts } })
    pass(AB)
    T.eq(set.pieces[icon].track, "both", "the old reading is kept as its pick")
    T.eq(R.DrawnBy(icon), "aura and cooldown bar", "the debuff's bar over a cooldown bar, as before")
    T.isnil(set.pieces[beside].track, "an icon looked the same either way: left alone")
    T.truthy(bar ~= nil)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- Bloodrage and Last Stand as icons. With a buff sound or Glow to recast on it,
-- 1.9.6 moved the spell to Daylight UI's own icon showing its cooldown alone.
-- Today the game's icon would draw it, which shows the buff's time first.
for _, case in ipairs({ { "buffSound", "dui:done" }, { "buffEndSound", "dui:done" }, { "clipGlow", true } }) do
T.test("cdm game: an older Bloodrage icon with " .. case[1] .. " keeps showing its cooldown alone", function()
    local DUI, AB, D, R = world({ known = { SHOUT, REND, BLOCK, RAGE, CLAP, WALL, 12975 } })
    local rage, stand = CW.ID(RAGE, UTILITY), CW.ID(12975, UTILITY)
    local set = oldLayout(D, { { id = rage, opts = { [case[1]] = case[2] } }, { id = stand, opts = { [case[1]] = case[2] } },
                               { id = CW.ID(REND, ESSENTIAL), opts = { [case[1]] = case[2] } } })
    pass(AB)
    for _, id in ipairs({ rage, stand }) do
        T.eq(set.pieces[id].track, "cooldown", "kept as a Cooldown pick")
        T.eq(R.DrawnBy(id), "own icon", "drawn by Daylight UI's cooldown icon, as before")
    end
    T.isnil(set.pieces[CW.ID(REND, ESSENTIAL)].track, "Rend's icon shows the same either way: left alone")
    T.eq(R.DrawnBy(CW.ID(REND, ESSENTIAL)), "game")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- A layout belongs to every character of the class that uses it, and the first
-- one to log in may not know every spell in it (a lower alt, other talents). A
-- piece it doesn't know is looked at once a character that knows it plays.
T.test("cdm game: an old piece the first character doesn't know is kept once one that knows it logs in", function()
    local DUI, AB, D, R = world({ known = { SHOUT, REND, CLAP, WALL } })
    local rage = CW.ID(RAGE, UTILITY)
    local set = oldLayout(D, { { id = rage, shape = "bar" }, { id = CW.ID(REND, ESSENTIAL), shape = "bar" } })
    pass(AB)
    T.truthy(set.tracksKept, "looked at")
    T.isnil(set.pieces[rage].track, "Bloodrage isn't known here: nothing to read yet")
    local saved = set
    -- Another warrior, who knows Bloodrage, opens the same layout.
    DUI, AB, D, R = world()
    set = D.Current()
    for k in pairs(set) do set[k] = nil end
    for k, v in pairs(saved) do set[k] = v end
    D.Changed()
    pass(AB)
    T.eq(set.pieces[rage].track, "cooldown", "the cooldown bar it was, kept now")
    T.eq(R.DrawnBy(rage), "cooldown bar")
    -- A piece placed after the update is never read the old way.
    local stand = CW.ID(12975, UTILITY)
    D.AddPiece(set, stand, "bar", 120, 0)
    pass(AB)
    T.isnil(set.pieces[stand].track, "Last Stand, placed now: today's reading")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A cooldown 1.9.6 remembered for a spell was kept per character, and the layout
-- is shared by the class: another warrior's memory counts as well, whoever logs
-- in first.
T.test("cdm game: an older layout reads the cooldowns every character of the class remembered", function()
    local DUI, AB, D, R = world()
    local chars = DUI.DB.Root().characters
    chars["Other - Realm"] = { class = "WARRIOR", cdmCooldowns = { [REND] = true } }
    chars["Mage - Realm"] = { class = "MAGE", cdmCooldowns = { [CLAP] = true } }
    local rend, clap = CW.ID(REND, ESSENTIAL), CW.ID(CLAP, ESSENTIAL)
    local set = oldLayout(D, { { id = rend, shape = "bar" } })
    pass(AB)
    T.eq(set.pieces[rend].track, "both", "another warrior's remembered cooldown: kept")
    T.eq(R.DrawnBy(rend), "aura and cooldown bar")
    T.truthy(clap ~= nil)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A world of another class: its rows from the game's data, its spells known.
local function classWorld(class, with, known, hidden)
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = class, friend = true },
                        target = { name = "Boar", reaction = 2 } })
        for _, id in ipairs(known) do stub.knownSpells[id] = true end
        CW.Install({ with = with, known = known, showAll = not hidden })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    return DUI, AB, AB.CdmData, AB.CdmRows, AB.CdmEffects
end

-- A paladin's Aura piece stands for every aura, each of which has its own buff
-- item in the game. Whichever aura is up, the piece is up: the item of the one
-- that isn't up mustn't answer for it. Devotion Aura's own piece watches Devotion
-- alone.
local DEVOTION, RETRIBUTION = 465, 7294
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a paladin's Aura piece is up while any one aura is (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("PALADIN", DEVOTION, { DEVOTION, RETRIBUTION })
    local set = D.Current()
    D.AddPiece(set, "aura", shape, 0, 0)
    set.pieces.aura.missingGlow = true
    pass(AB)
    local function holder()
        return shape == "bar" and AB.CdmBars.AuraFrame("aura") or AB.CdmAuras.Frame("aura")
    end
    T.truthy(Fx.GlowShown(holder()), "no aura up: the missing glow")
    for _, aura in ipairs({ DEVOTION, RETRIBUTION }) do
        for _, fight in ipairs({ false, true }) do
            if fight then stub.EnterCombat() end
            CW.Aura("player", aura); stub.RunTimers()
            T.truthy(R.Tracked("aura"), aura .. ": the game's items tell")
            T.falsy(Fx.GlowShown(holder()), aura .. " up" .. (fight and " in a fight" or "") .. ": no glow")
            CW.Unaura("player", aura); stub.RunTimers()
            T.truthy(Fx.GlowShown(holder()), aura .. " gone" .. (fight and " in a fight" or "") .. ": the glow again")
            if fight then stub.LeaveCombat() end
        end
    end
    local ids = AB.CdmAuras.SpellIDs(CW.ID(DEVOTION, BUFFS))
    T.truthy(ids[DEVOTION], "Devotion Aura's own piece watches Devotion")
    T.isnil(ids[RETRIBUTION], "and not Retribution Aura")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The Blessing piece is the same kind of piece: any long Blessing on you counts,
-- each has its own buff item, and the first item found mustn't answer for all of
-- them (only Blessing of Might used to count).
local MIGHT, KINGS, WISDOM = 19740, 20217, 19742
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a paladin's Blessing piece is up while any one Blessing is (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("PALADIN", MIGHT, { MIGHT, KINGS, WISDOM })
    local set = D.Current()
    D.AddPiece(set, "blessing", shape, 0, 0)
    set.pieces.blessing.missingGlow = true
    pass(AB)
    local function holder()
        return shape == "bar" and AB.CdmBars.AuraFrame("blessing") or AB.CdmAuras.Frame("blessing")
    end
    T.truthy(Fx.GlowShown(holder()), "no Blessing up: the missing glow")
    for _, b in ipairs({ MIGHT, KINGS, WISDOM }) do
        for _, fight in ipairs({ false, true }) do
            if fight then stub.EnterCombat() end
            CW.Aura("player", b, { duration = 300 }); stub.RunTimers()
            T.falsy(Fx.GlowShown(holder()), b .. " up" .. (fight and " in a fight" or "") .. ": no glow")
            CW.Unaura("player", b); stub.RunTimers()
            T.truthy(Fx.GlowShown(holder()), b .. " gone" .. (fight and " in a fight" or "") .. ": the glow again")
            if fight then stub.LeaveCombat() end
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- Touch of Weakness's buff row links the debuff it leaves on whoever hits you
-- (2943 and up), and the game's item, finding nothing on you, looks on your
-- target and goes active for that debuff. The buff is on you: once it's used up
-- it's missing, whatever your target carries.
local TOUCH, TOUCH_DEBUFF = 2652, 2943
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Touch of Weakness reads missing once used up, its debuff on your target (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("PRIEST", TOUCH, { TOUCH })
    local id = CW.ID(TOUCH, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].missingGlow = true
    pass(AB)
    local function lit() return shape == "bar" and AB.CdmBars.AuraFrame(id) or CW.Item(id) end
    CW.Aura("player", TOUCH); stub.RunTimers()
    T.falsy(Fx.GlowShown(lit()), "the buff is up: no glow")
    stub.EnterCombat()
    CW.Unaura("player", TOUCH)
    CW.Aura("target", TOUCH_DEBUFF, { harmful = true, duration = 120 }); stub.RunTimers()
    T.truthy(CW.Item(id).isActive, "the game's item went active for the debuff on your target")
    T.truthy(Fx.GlowShown(lit()), "used up: missing, so it glows")
    CW.Aura("player", TOUCH); stub.RunTimers()
    T.falsy(Fx.GlowShown(lit()), "cast again: up")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- Demonic Brand's row (a talent) says selfAura like Touch of Weakness's, but its
-- linked aura is the brand your Searing Pain leaves on your target, and the game's
-- item finds it there. That brand is the thing to show (a player's bar never came
-- up). Improved Shadow Bolt's Shadow Vulnerability is the same kind of row.
for _, talent in ipairs({ { 1293695, 1293696, "Demonic Brand" }, { 17793, 17794, "Shadow Vulnerability" } }) do
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: " .. talent[3] .. " on your target is up (" .. shape .. ")", function()
    local TALENT, DEBUFF = talent[1], talent[2]
    local DUI, AB, D, R, Fx = classWorld("WARLOCK", TALENT, { TALENT })
    local id = CW.ID(TALENT, BUFFS)
    T.truthy(id, "the game has a buff row for it")
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].missingGlow = true
    pass(AB)
    local function lit() return shape == "bar" and AB.CdmBars.AuraFrame(id) or CW.Item(id) end
    -- The game's icon row hides an inactive item, so only a bar shows "missing" then.
    if shape == "bar" then
        T.truthy(Fx.GlowShown(lit()), "not up yet: missing")
        local h, onTarget = AB.CdmBars.AuraFrame(id), false
        for _, k in ipairs(h.containers or {}) do
            if k.unit == "target" then onTarget = true end
        end
        T.truthy(onTarget, "the bar watches your target for it")
    end
    for _, fight in ipairs({ false, true }) do
        if fight then stub.EnterCombat() end
        CW.Aura("target", DEBUFF, { harmful = true, duration = 10, applications = 3 }); stub.RunTimers()
        T.truthy(CW.Item(id).isActive, "the game's item went active for it")
        T.falsy(Fx.GlowShown(lit()), "on your target" .. (fight and " in a fight" or "") .. ": up, no missing glow")
        CW.Unaura("target", DEBUFF); stub.RunTimers()
        if shape == "bar" then
            T.truthy(Fx.GlowShown(lit()), "gone" .. (fight and " in a fight" or "") .. ": missing again")
        end
        if fight then stub.LeaveCombat() end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end

-- A player's Lightning Mastery (2 min cooldown, a 15 s buff on you), set to Both
-- with When ready Hide: shown while the buff is up and on cooldown, then hidden
-- once both are over. It stayed shown after its first use until a reload. The
-- game's icon counts the buff's time on its own frame, which can run out a moment
-- before the client takes the buff off (frameFirst).
local LIGHTNING_MASTERY = 16166
for _, fight in ipairs({ false, true }) do
for _, frameFirst in ipairs({ false, true }) do
T.test("cdm game: Both with When ready Hide hides again after the buff and cooldown end (fight "
    .. tostring(fight) .. ", frame first " .. tostring(frameFirst) .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("SHAMAN", LIGHTNING_MASTERY, { LIGHTNING_MASTERY })
    local id = CW.ID(LIGHTNING_MASTERY, ESSENTIAL)
    T.truthy(id, "its cooldown row")
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    set.pieces[id].track = "both"
    set.pieces[id].onReady = "hide"
    set.pieces[id].buffEndSound = "dui:done"
    pass(AB)
    local function item() return CW.Item(id) end
    local function frameDone()
        local cd = item().Cooldown
        local f = cd and cd:GetScript("OnCooldownDone")
        if f then f(cd) end
        stub.RunTimers()
    end
    T.eq(R.DrawnBy(id), "game")
    T.eq(item():GetAlpha(), 0, "ready: hidden")
    if fight then stub.EnterCombat(); stub.RunTimers() end
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", LIGHTNING_MASTERY)
    CW.Cooldown(LIGHTNING_MASTERY, 120)
    CW.Aura("player", LIGHTNING_MASTERY, { duration = 15 }); stub.RunTimers()
    T.eq(item():GetAlpha(), 1, "buff up and on cooldown: shown")
    stub.Advance(15)
    if frameFirst then frameDone() end
    CW.Unaura("player", LIGHTNING_MASTERY); stub.RunTimers()
    T.eq(item():GetAlpha(), 1, "buff over, still on cooldown: shown")
    stub.Advance(105)
    CW.Cooldown(LIGHTNING_MASTERY, nil)
    frameDone()
    T.eq(item():GetAlpha(), 0, "cooldown over: hidden again")
    if fight then stub.LeaveCombat(); stub.RunTimers() end
    T.eq(item():GetAlpha(), 0, "and after the fight")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end

-- The client the way its docs put it: a cooldown is "active" while it has a start
-- and a length, whatever the clock says, so one that just ran out still reads
-- active until the client forgets it, and no event marks that moment. In a fight
-- the times are secret. Returns start(spell, length) and forget(spell).
local function clientCooldowns()
    local running = {}
    C_Spell.GetSpellCooldown = function(id)
        local c = running[id] or { start = 0, length = 0 }
        local s, d = c.start, c.length
        if stub.AurasRestricted() and (stub.inGame or 0) == 0 then s, d = stub.Secret(s), stub.Secret(d) end
        return { startTime = s, duration = d, isEnabled = true, modRate = 1, isActive = c.start > 0 and c.length > 0 }
    end
    return function(id, length)
        running[id] = { start = GetTime(), length = length }
        CW.Cooldown(id, length)
        stub.RunTimers()
    end, function(id) running[id] = nil; CW.cooldowns[id] = nil end
end
local function frameRanOut(cd)
    local f = cd:GetScript("OnCooldownDone")
    if f then f(cd) end
    stub.RunTimers()
end

for _, shape in ipairs({ "icon", "bar" }) do
for _, fight in ipairs({ false, true }) do
T.test("cdm game: When ready Hide holds when the game still calls the ended cooldown active (" .. shape
    .. ", fight " .. tostring(fight) .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("SHAMAN", LIGHTNING_MASTERY, { LIGHTNING_MASTERY })
    local start, forget = clientCooldowns()
    local id = CW.ID(LIGHTNING_MASTERY, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].track, set.pieces[id].onReady = "both", "hide"
    set.pieces[id].readySound = "dui:done"
    pass(AB)
    local sounds = 0
    local alert = DUI.Sound.Alert
    DUI.Sound.Alert = function(...) sounds = sounds + 1; return alert(...) end
    local function item() return shape == "bar" and AB.CdmBars.AuraFrame(id) or CW.Item(id) end
    local function ranOut() frameRanOut(shape == "bar" and item().Timer or item().Cooldown) end
    stub.Advance(Fx.SETTLE + 1)
    T.eq(item():GetAlpha(), 0, "ready: hidden")
    for turn = 1, 2 do
        if fight then stub.EnterCombat(); stub.RunTimers() end
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. turn, LIGHTNING_MASTERY)
        start(LIGHTNING_MASTERY, 180)
        CW.Aura("player", LIGHTNING_MASTERY, { duration = 15 }); stub.RunTimers()
        T.eq(item():GetAlpha(), 1, "buff up: shown")
        stub.Advance(15)
        if shape == "icon" then ranOut() end
        T.eq(item():GetAlpha(), 1, "the buff's time ran out on the icon: the cooldown goes on")
        CW.Unaura("player", LIGHTNING_MASTERY); stub.RunTimers()
        T.eq(item():GetAlpha(), 1, "buff over, on cooldown: shown")
        T.eq(sounds, turn - 1, "and no ready sound")
        stub.Advance(165)
        ranOut()
        T.eq(item():GetAlpha(), 0, "the cooldown ran out: hidden")
        T.eq(sounds, turn, "ready: the sound")
        pass(AB)
        T.eq(item():GetAlpha(), 0, "still hidden after another pass")
        stub.Advance(Fx.LATE + 0.1); stub.RunTimers()
        T.eq(item():GetAlpha(), 0, "still hidden a second later")
        if fight then stub.LeaveCombat(); stub.RunTimers(); pass(AB) end
        T.eq(item():GetAlpha(), 0, "still hidden after the fight")
        forget(LIGHTNING_MASTERY)
        pass(AB)
        T.eq(item():GetAlpha(), 0, "and once the game forgot it")
    end
    DUI.Sound.Alert = alert
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end

-- The other side of it: a cooldown that starts again right after the last one ran
-- out, with no cast of that spell (a cooldown shared with another spell), is a real
-- one, in a fight too, where only the event names it.
for _, fight in ipairs({ false, true }) do
T.test("cdm game: a new cooldown right after the last one ended counts (fight " .. tostring(fight) .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("SHAMAN", LIGHTNING_MASTERY, { LIGHTNING_MASTERY })
    local start = clientCooldowns()
    local id = CW.ID(LIGHTNING_MASTERY, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    set.pieces[id].track, set.pieces[id].onReady = "both", "hide"
    pass(AB)
    if fight then stub.EnterCombat(); stub.RunTimers() end
    start(LIGHTNING_MASTERY, 6)
    T.eq(CW.Item(id):GetAlpha(), 1, "on cooldown: shown")
    stub.Advance(6)
    frameRanOut(CW.Item(id).Cooldown)
    T.eq(CW.Item(id):GetAlpha(), 0, "ran out: hidden")
    start(LIGHTNING_MASTERY, 6)
    T.eq(CW.Item(id):GetAlpha(), 1, "on cooldown again: shown")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The Skyborne racials' rows link two buffs: a short one, and an hour-long one when
-- cast on a ley line or a convergence. The game's icon takes either, so the long one
-- covered the cooldown for that whole hour.
local UTILITY = 1
local RACIALS = {
    { name = "Skysight", spell = 1259686, short = 1259688, long = 1270893, lasts = 30 },
    { name = "Read Leyline", spell = 1259705, short = 1270842, long = 1259691, lasts = 15 },
}
-- The spell ids the client looks for, over every container of a holder.
local function watched(h)
    local out = {}
    for _, k in ipairs(h and h.containers or {}) do
        for sid in pairs(k.c.__groups.a.opts.candidateFilters.includeSpellIDs or {}) do out[sid] = true end
    end
    return out
end
for _, racial in ipairs(RACIALS) do
for _, shape in ipairs({ "icon", "bar" }) do
for _, row in ipairs({ UTILITY, BUFFS }) do
T.test(string.format("cdm game: %s shows its cooldown, not the hour-long buff (%s, row %d)", racial.name, shape, row), function()
    local DUI, AB, D, R = classWorld("SHAMAN", racial.spell, { racial.spell })
    local id = CW.ID(racial.spell, row)
    T.truthy(id, "the game has a row for it")
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].onReady = "hide"
    pass(AB)
    local function holder() return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id) end
    local function piece() return shape == "bar" and holder() or AB.CdmOwn.Frame(id) end
    T.eq(R.DrawnBy(id), "aura and cooldown " .. shape, "left unset: drawn by Daylight UI")
    T.falsy(watched(holder())[racial.long], "the hour-long buff isn't looked for")
    T.truthy(watched(holder())[racial.short], "the short one is")
    stub.Advance(5)
    CW.Aura("player", racial.long, { duration = 3600 }); stub.RunTimers()
    T.eq(piece():GetAlpha(), 0, "ready with the hour-long buff up: still hidden")
    CW.Cooldown(racial.spell, 120)
    CW.Aura("player", racial.short, { duration = racial.lasts }); stub.RunTimers()
    T.eq(piece():GetAlpha(), 1, "cast: shown")
    CW.Unaura("player", racial.short); stub.RunTimers()
    T.eq(piece():GetAlpha(), 1, "the short buff gone, on cooldown: shown")
    stub.EnterCombat(); pass(AB)
    T.eq(piece():GetAlpha(), 1, "in a fight too")
    CW.Cooldown(racial.spell, nil); stub.RunTimers()
    T.eq(piece():GetAlpha(), 0, "ready again: hidden")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A piece set to show only the buff has no cooldown to cover, so it keeps both buffs
-- as before, and a new pick takes over right away.
T.test(string.format("cdm game: %s set to Buff only keeps its hour-long buff (%s, row %d)", racial.name, shape, row), function()
    local DUI, AB, D, R = classWorld("SHAMAN", racial.spell, { racial.spell })
    local id = CW.ID(racial.spell, row)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].track = "buff"
    CW.Aura("player", racial.long, { duration = 3600 })
    pass(AB)
    T.truthy(AB.CdmAuras.SpellIDs(id)[racial.long] and AB.CdmAuras.SpellIDs(id)[racial.short], "both buffs count")
    T.eq(R.DrawnBy(id), shape == "bar" and "aura bar" or row == BUFFS and "game" or "aura icon", "drawn as before")
    local function holder() return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id) end
    set.pieces[id].track = "both"; D.Changed(); pass(AB)
    T.falsy(watched(holder())[racial.long], "picked Both: the hour-long one is left out")
    set.pieces[id].track = "buff"; D.Changed(); pass(AB)
    if R.DrawnBy(id) ~= "game" then T.truthy(watched(holder())[racial.long], "Buff only again: back") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end
end

-- New candidate filters make the client hand each button its aura again (a full
-- rebuild), which replays the slide-in. SPELLS_CHANGED comes often, so the filters
-- go out again only when a spell's ids really changed.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: SPELLS_CHANGED with the same spells leaves the aura containers alone (" .. shape .. ")", function()
    local DUI, AB, D, R = world()
    local set = D.Current()
    -- Battle Shout is a buff others cast too, so Daylight UI's own holder draws it.
    local shout = CW.ID(SHOUT, BUFFS)
    D.AddPiece(set, shout, shape, 60, 0)
    pass(AB)
    local h = shape == "bar" and AB.CdmBars.AuraFrame(shout) or AB.CdmAuras.Frame(shout)
    T.truthy(h and h.containers and h.containers[1], "Battle Shout has a container of Daylight UI's")
    local c = h.containers[1].c
    local n = c.__candidateSets or 0
    stub.FireEvent("SPELLS_CHANGED"); stub.RunTimers()
    T.eq(c.__candidateSets or 0, n, "same spells: no new filters")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The game's buff icon is the word on a buff. A row set to show only in combat has
-- no icon to ask until a fight starts, but out of one auras read plainly, so the
-- buff can be told all the time: its options work and the card keeps offering them.
-- A row that's hidden for good, or a buff the game's layout still hides, has no icon
-- in a fight either. There the holder's own client button is the word: the aura
-- read plainly in town, and in a fight its button coming up or going (the same tell
-- a buff anyone can cast uses), so the options work there too.
local THORNS = 467
local PACK = 17007   -- Leader of the Pack: on no group list, so only the game's icon can tell it
local NO_ICON = {
    { "its row only shows in combat", true, function() CW.Setting("BuffIconCooldownViewer", "VisibleSetting", Enum.CooldownViewerVisibleSetting.InCombat) end },
    { "its row is hidden", false, function() CW.Setting("BuffIconCooldownViewer", "VisibleSetting", Enum.CooldownViewerVisibleSetting.Hidden) end },
    { "the game's layout hides the buff", false, nil, true },
}
for _, case in ipairs(NO_ICON) do
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a buff with no game icon to ask right now, " .. case[1] .. " (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("DRUID", PACK, { PACK }, case[4])
    local id = CW.ID(PACK, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].missing, set.pieces[id].missingGlow = true, true
    pass(AB)
    if case[3] then
        -- Leader of the Pack is hidden by default. Daylight UI switched it on in the game's
        -- layout at login, and remembers that it did.
        DUI.DB.Character().cdmSwitched = { [id] = BUFFS }
        case[3](); stub.RunTimers()
        T.falsy(BuffIconCooldownViewer:IsShown(), "the game's row is out of sight")
    end
    local function holder()
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    end
    if not case[2] then
        local function button()
            for _, k in ipairs(holder().containers) do
                if k.unit == "player" and k.filter == "HELPFUL|INCLUDE_NAME_PLATE_ONLY" then return k.c.__groups.a.button end
            end
        end
        T.truthy(R.Tracked(id), "its own button answers: the card offers Hide, the glows and the sounds")
        T.truthy(Fx.GlowShown(holder()), "not up, read plainly in town: the missing glow")
        CW.Aura("player", PACK, { duration = 600 }); stub.AuraVisible(button(), true); stub.RunTimers()
        T.truthy(R.Tracked(id), "still offered while it's up")
        T.falsy(Fx.GlowShown(holder()), "up: no glow")
        stub.Advance(1)
        stub.EnterCombat(); stub.FireEvent("PLAYER_IN_COMBAT_CHANGED", true)
        -- The client hands every button its aura again as a fight starts.
        stub.AuraVisible(button(), false); stub.AuraVisible(button(), true); stub.RunTimers()
        T.falsy(Fx.GlowShown(holder()), "up in a fight: no glow")
        stub.Advance(5)
        CW.Unaura("player", PACK); stub.AuraVisible(button(), false); stub.RunTimers()
        T.truthy(Fx.GlowShown(holder()), "dropped in a fight: its button went, so the glow")
        stub.Advance(5)
        CW.Aura("player", PACK, { duration = 600 }); stub.AuraVisible(button(), true); stub.RunTimers()
        T.falsy(Fx.GlowShown(holder()), "back up in the fight: no glow")
        stub.LeaveCombat(); stub.FireEvent("PLAYER_IN_COMBAT_CHANGED", false); stub.RunTimers()
        T.truthy(R.Tracked(id), "still offered after the fight")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        return
    end
    T.truthy(R.Tracked(id), "the card offers Hide, the glows and the sounds")
    T.truthy(Fx.GlowShown(holder()), "not up: the missing glow")
    CW.Aura("player", PACK, { duration = 600 }); stub.RunTimers()
    T.truthy(R.Tracked(id), "still offered while it's up")
    T.falsy(Fx.GlowShown(holder()), "up: no glow")
    CW.Unaura("player", PACK); stub.RunTimers()
    T.truthy(R.Tracked(id), "and after it dropped")
    T.truthy(Fx.GlowShown(holder()), "gone: the glow again")
    -- In a fight the game's row is back, and its icon answers again.
    stub.EnterCombat(); stub.FireEvent("PLAYER_IN_COMBAT_CHANGED", true); stub.RunTimers()
    T.truthy(BuffIconCooldownViewer:IsShown(), "the game's row shows in a fight")
    -- There the game's icon draws it again, a stand-in while it's down.
    local function lit()
        return holder(), CW.Item(id), AB.CdmOwn.PlaceholderFrame(id, shape)
    end
    local function glows()
        for _, f in ipairs({ lit() }) do
            if f and f:IsShown() and Fx.GlowShown(f) then return true end
        end
        return false
    end
    T.truthy(glows(), "missing in a fight: the glow")
    CW.Aura("player", PACK, { duration = 600 }); stub.RunTimers()
    T.falsy(glows(), "up in a fight: no glow")
    CW.Unaura("player", PACK); stub.RunTimers()
    T.truthy(glows(), "dropped in a fight: the glow again")
    stub.LeaveCombat(); stub.FireEvent("PLAYER_IN_COMBAT_CHANGED", false); stub.RunTimers()
    T.falsy(BuffIconCooldownViewer:IsShown(), "the row goes again after the fight")
    T.truthy(R.Tracked(id), "still offered")
    T.truthy(Fx.GlowShown(holder()), "and the glow stays")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end

-- A spell placed a moment ago has its card drawn before a pass has looked at it.
-- With no game icon for its buff, the pass finds its own button answers, so the
-- rows the card already offers stay and it isn't drawn again for nothing.
T.test("cdm game: a just-placed buff with no game icon keeps its card's rows once looked at", function()
    local DUI, AB, D, R = classWorld("DRUID", PACK, { PACK }, true)
    local id = CW.ID(PACK, BUFFS)
    local Ed, Card = AB.CdmEditor, AB.CdmCard
    Ed.Open(1); stub.RunTimers()
    D.AddPiece(D.Current(), id, "icon", 0, 0)
    D.Changed()
    Ed.Select(id)
    T.truthy(Card.Shown(), "its card is up")
    T.isnil(R.Tracked(id), "no pass has looked at it yet")
    local draws, draw = 0, Card.Draw
    Card.Draw = function(...) draws = draws + 1; return draw(...) end
    R.Refresh(); stub.RunTimers()
    T.eq(R.Tracked(id), true, "the pass found its own button to ask")
    T.eq(draws, 0, "the card already offered its rows")
    R.Refresh(); stub.RunTimers()
    T.eq(draws, 0, "nor again while nothing changed")
    Card.Draw = draw
    Ed.Close()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm game: a set glow color shows the row's reset arrow, and the arrow puts it back on the accent", function()
    local DUI, AB, D = classWorld("DRUID", THORNS, { THORNS }, true)
    local id = CW.ID(THORNS, BUFFS)
    local Ed, Card, O = AB.CdmEditor, AB.CdmCard, DUI.Options
    Ed.Open(1); stub.RunTimers()
    D.AddPiece(D.Current(), id, "icon", 0, 0)
    D.Changed()
    Ed.Select(id)
    local item, row
    for _, rows in pairs(Card.ROWS) do
        for _, r in ipairs(rows) do
            if r.item and r.item.key == "cdm.card.readyGlowColor" then item, row = r.item, r.frame end
        end
    end
    T.truthy(item, "the ready glow color row")
    T.truthy(row and row.reset, "the card row has a reset arrow")
    T.truthy(O.IsDefault({}, item), "unset")
    row.Refresh(); stub.RunTimers()
    T.falsy(row.reset:IsShown(), "unset: no arrow")
    item.set({ 0, 1, 0 })
    row.Refresh(); stub.RunTimers()
    T.falsy(O.IsDefault({}, item), "set")
    T.truthy(row.reset:IsShown(), "set: the arrow shows")
    row.reset:GetScript("OnClick")(row.reset)
    stub.RunTimers()
    T.isnil(D.Current().pieces[id].readyGlowColor, "the arrow clears it")
    local r, g, b = DUI.Style.Accent()
    T.rgb(item.get(), { r, g, b }, "so the row shows the accent")
    T.truthy(O.IsDefault({}, item))
    Ed.Close()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A buff row hidden in Edit Mode, or a buff the game's layout leaves out, once left
-- the card with a note in place of its up and missing options. Its own button
-- answers now, so the options are there and the note isn't.
for _, case in ipairs({ { "its row is hidden" }, { "the game's layout hides the buff" } }) do
T.test("cdm game: the card keeps a buff's up and missing options with no game icon, " .. case[1], function()
    local DUI, AB, D, R = classWorld("DRUID", PACK, { PACK }, case[1] ~= "its row is hidden")
    if case[1] == "its row is hidden" then
        CW.Setting("BuffIconCooldownViewer", "VisibleSetting", Enum.CooldownViewerVisibleSetting.Hidden); stub.RunTimers()
    end
    local id = CW.ID(PACK, BUFFS)
    local Ed, Card = AB.CdmEditor, AB.CdmCard
    Ed.Open(1); stub.RunTimers()
    D.AddPiece(D.Current(), id, "icon", 0, 0)
    D.Changed()
    Ed.Select(id)
    R.Refresh(); stub.RunTimers()
    T.eq(R.Tracked(id), true)
    Card.SetTab("show")
    local set = D.Current()
    local note, up
    for _, r in ipairs(Card.ROWS.show) do
        if r.box == "note" then note = r end
        if r.item and r.item.key == "cdm.card.buffUp" then up = r end
    end
    T.falsy(note.show(set, id, set.pieces[id]), "no note on the Behavior tab")
    T.truthy(up.show(set, id, set.pieces[id]), "Buff up's Visibility is offered")
    Ed.Close()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The game's item finds an aura only by the spell ids its row lists. Some rows
-- stop at rank 1: Sap's lists none of the debuffs its higher ranks leave, and
-- Touch of Weakness's lists the debuff on your attacker but not the buff's own
-- higher ranks. With such a rank learned the item stays dark while the aura is up,
-- so its "down" is no answer and Daylight UI draws the aura itself.
local SAP, SAP_2 = 6770, 2070
local TOUCH_3 = 19262
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Sap from a rank the game's row doesn't list shows on the sapped target (" .. shape .. ")", function()
    stub.knownSpells = {}
    local DUI, AB, D, R = classWorld("ROGUE", SAP, { SAP, SAP_2 })
    local id = CW.ID(SAP, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    pass(AB)
    stub.EnterCombat()
    CW.Aura("target", SAP_2, { harmful = true, duration = 35 }); stub.RunTimers()
    T.falsy(CW.Item(id).isActive, "the game's item never sees rank 2's debuff")
    T.eq(R.DrawnBy(id), shape == "bar" and "aura bar" or "aura icon", "so Daylight UI draws it")
    T.truthy(pieceFrame(id):IsShown(), "and its piece is on screen")
    local h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    T.truthy(h.ids[SAP_2], "watching rank 2's debuff")
    local onTarget = false
    for _, k in ipairs(h.containers) do
        if k.unit == "target" and string.find(k.filter, "HARMFUL", 1, true) then onTarget = true end
    end
    T.truthy(onTarget, "among your debuffs on the target")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm game: Touch of Weakness from a rank the game's row doesn't list isn't called missing (" .. shape .. ")", function()
    stub.knownSpells = {}
    local DUI, AB, D, R, Fx = classWorld("PRIEST", TOUCH, { TOUCH, 19261, TOUCH_3 })
    local id = CW.ID(TOUCH, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].missingGlow = true
    pass(AB)
    CW.Aura("player", TOUCH_3, { duration = 600 }); stub.RunTimers()
    stub.EnterCombat(); stub.RunTimers()
    T.falsy(CW.Item(id).isActive, "the game's item never sees rank 3's buff")
    T.eq(R.DrawnBy(id), shape == "bar" and "aura bar" or "aura icon", "so Daylight UI draws it")
    local h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    T.truthy(h.ids[TOUCH_3], "watching rank 3's buff")
    T.falsy(Fx.GlowShown(h), "the buff is up: no missing glow from the item's silence")
    T.truthy(R.Tracked(id), "its own button answers in a fight, so the card keeps the state rows")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm game: a row that lists every rank you know keeps the game's item as its word (" .. shape .. ")", function()
    stub.knownSpells = {}
    local DUI, AB, D, R = classWorld("ROGUE", SAP, { SAP })
    local id = CW.ID(SAP, BUFFS)
    D.AddPiece(D.Current(), id, shape, 0, 0)
    pass(AB)
    T.falsy(AB.CdmAuras.GameBlind(id), "rank 1 alone is on the row")
    CW.Aura("target", SAP, { harmful = true, duration = 25 }); stub.RunTimers()
    T.truthy(CW.Item(id).isActive, "the game's item sees it")
    T.truthy(R.Tracked(id), "and answers for it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- A player's warrior: Battle Shout set to Buff only, Buff up Hide, Buff missing
-- Show with its glow, every stance on, hooked right of another spell in a group
-- shown only in a fight, with Slide over on. While a shout is on you it stays out
-- of sight, in a fight too (auras secret), yours or another warrior's: the game's
-- own item only ever lights for yours, so with someone else's up it read as
-- missing and showed, glowing.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Battle Shout set to show only while missing stays hidden while any shout is up (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = world({ known = { SHOUT, 5242, 6192, 11549, 11550, 11551, 25289, REND, CLAP } })
    local shout, rend = CW.ID(SHOUT, BUFFS), CW.ID(REND, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, rend, "icon", 0, 0)
    D.AddPiece(set, shout, shape, 0, 0)
    T.truthy(D.Hook(set, shout, rend, "right", "center"))
    local p = set.pieces[shout]
    p.track, p.hideActive, p.missing, p.missingGlow = "buff", true, true, true
    T.truthy(D.SetChainValue(set, rend, "combat", true))
    T.truthy(D.SetChainValue(set, rend, "collapse", true))
    pass(AB)
    local function holder()
        return shape == "bar" and AB.CdmBars.AuraFrame(shout) or AB.CdmAuras.Frame(shout)
    end
    -- The fake container doesn't match auras itself. As the client's does, it shows
    -- its button for any caster's shout on you (HELPFUL, no PLAYER), in a fight too.
    local function button()
        local h = holder()
        for _, k in ipairs(h.containers) do
            if k.unit == "player" and k.filter == "HELPFUL|INCLUDE_NAME_PLATE_ONLY" then return k.c.__groups.a.button, k.c end
        end
    end
    local function shoutOn(from)
        CW.Aura("player", 25289, { duration = 120, sourceUnit = from })
        stub.AuraVisible((button()), true); stub.RunTimers()
    end
    local function shoutOff()
        CW.Unaura("player", 25289)
        stub.AuraVisible((button()), false); stub.RunTimers()
    end
    -- What a player sees of it: the client's button, the icon kept in its spot,
    -- the glow.
    local function seen()
        local h = holder()
        local out = {}
        local btn, c = button()
        if btn.__auraShown and c:GetAlpha() > 0 then out[#out + 1] = "button" end
        if h.underBox and h.underBox:IsShown() and (h.underAlpha or 1) > 0 then out[#out + 1] = "icon" end
        if Fx.GlowShown(h) then out[#out + 1] = "glow" end
        return #out == 0 and "hidden" or table.concat(out, "+")
    end
    -- A bar keeps an empty bar in its spot, under the glow.
    local missing = shape == "bar" and "glow" or "icon+glow"
    shoutOn()
    T.eq(R.DrawnBy(shout), shape == "bar" and "aura bar" or "aura icon", "drawn by Daylight UI's holder")
    T.truthy(R.Tracked(shout), "the card offers Buff up and Buff missing")
    T.eq(seen(), "hidden", "your shout, out of a fight: hidden")
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    T.eq(seen(), "hidden", "a fight starts: hidden")
    shoutOff(); shoutOn()
    T.eq(seen(), "hidden", "shouted again over it: hidden")
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM"); stub.RunTimers()
    T.eq(seen(), "hidden", "a stance swap: hidden")
    shoutOff()
    T.eq(seen(), missing, "ran out: shown, glowing")
    -- Another warrior's shout takes the place of yours.
    shoutOn("party1")
    T.falsy(CW.Item(shout).isActive, "the game's item never lights for someone else's")
    T.eq(seen(), "hidden", "another warrior's shout in a fight: hidden")
    shoutOff()
    T.eq(seen(), missing, "theirs ran out: shown, glowing")
    shoutOn("party1")
    stub.LeaveCombat(); stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    T.eq(seen(), "hidden", "theirs as the fight ends: hidden")
    shoutOff()
    T.eq(seen(), missing, "theirs gone out of a fight: shown")
    shoutOn("party1")
    T.eq(seen(), "hidden", "theirs out of a fight: hidden")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- A group buff (Thorns) is drawn by Daylight UI's holder, which shows anyone's
-- copy. With no game icon at all (its row hidden in Edit Mode) the holder's own
-- button still tells whether it's up, in a fight too.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a group buff with its row hidden is still told by its own button (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("DRUID", THORNS, { THORNS })
    local id = CW.ID(THORNS, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].missing, set.pieces[id].missingGlow = true, true
    CW.Setting("BuffIconCooldownViewer", "VisibleSetting", Enum.CooldownViewerVisibleSetting.Hidden)
    pass(AB)
    local h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    local btn = h.containers[1].c.__groups.a.button
    T.truthy(R.Tracked(id), "the card offers its up and missing rows")
    T.truthy(Fx.GlowShown(h), "not up: the missing glow")
    stub.EnterCombat(); stub.RunTimers()
    CW.Aura("player", THORNS, { duration = 600, sourceUnit = "party1" })
    stub.AuraVisible(btn, true); stub.RunTimers()
    T.falsy(Fx.GlowShown(h), "a friend's Thorns in a fight: up, no glow")
    CW.Unaura("player", THORNS)
    stub.AuraVisible(btn, false); stub.RunTimers()
    T.truthy(Fx.GlowShown(h), "gone in a fight: the glow again")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- A druid's Mark of the Wild, cast on them by another druid before the pull, set
-- to show only while missing (Buff up Hide, Buff missing Show with its glow). The
-- game's item never lights for someone else's cast, so in a fight the holder's own
-- word is all there is. Out of a fight that's a plain read of the aura; in one, the
-- client's button playing its shown animation (A.WatchShown). In game that tell
-- left the buff showing all fight (a player's report), so here it stays silent
-- through the fight: what was read before the pull has to carry it, up to the
-- aura's known end.
local MARK, MARK_TOP = 1126, 9885
local MARK_RANKS = { 1126, 5232, 6756, 5234, 8907, 9884, 9885 }
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: another druid's Mark of the Wild cast before the pull stays hidden all fight (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("DRUID", MARK, MARK_RANKS)
    local id = CW.ID(MARK, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    local p = set.pieces[id]
    p.track, p.hideActive, p.missing, p.missingGlow = "buff", true, true, true
    pass(AB)
    local function holder()
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    end
    local function seen()
        local h = holder()
        local out = {}
        if h.underBox and h.underBox:IsShown() and (h.underAlpha or 1) > 0 then out[#out + 1] = "icon" end
        if Fx.GlowShown(h) then out[#out + 1] = "glow" end
        return #out == 0 and "hidden" or table.concat(out, "+")
    end
    local missing = shape == "bar" and "glow" or "icon+glow"
    T.eq(seen(), missing, "not up: the reminder")
    CW.Aura("player", MARK_TOP, { duration = 1800, sourceUnit = "party1" }); stub.RunTimers()
    T.falsy(CW.Item(id).isActive, "the game's item never lights for another druid's cast")
    T.eq(R.DrawnBy(id), shape == "bar" and "aura bar" or "aura icon", "drawn by Daylight UI's holder")
    T.eq(seen(), "hidden", "up out of a fight: hidden")
    stub.Advance(60)
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    T.eq(seen(), "hidden", "a fight starts with it up: still hidden")
    stub.Advance(30); R.Refresh(); stub.RunTimers()
    T.eq(seen(), "hidden", "half a minute in: still hidden")
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM"); stub.RunTimers()
    T.eq(seen(), "hidden", "a form swap: still hidden")
    -- It runs out in the fight: missing, so it shows.
    stub.Advance(1800); stub.RunTimers(); stub.RunTimers()
    T.eq(seen(), missing, "ran out in the fight: the reminder")
    stub.LeaveCombat(); stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Where the client's button tell does speak in the fight, it wins over what was
-- read before: a copy dispelled or clicked off mid-fight shows as missing at once.
T.test("cdm game: another druid's Mark of the Wild taken off mid-fight shows as missing (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("DRUID", MARK, MARK_RANKS)
    local id = CW.ID(MARK, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    local p = set.pieces[id]
    p.track, p.hideActive, p.missing, p.missingGlow = "buff", true, true, true
    pass(AB)
    local function holder()
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    end
    local function button()
        for _, k in ipairs(holder().containers) do
            if k.unit == "player" and k.filter == "HELPFUL|INCLUDE_NAME_PLATE_ONLY" then return k.c.__groups.a.button end
        end
    end
    CW.Aura("player", MARK_TOP, { duration = 1800, sourceUnit = "party1" })
    stub.AuraVisible(button(), true); stub.RunTimers()
    T.falsy(Fx.GlowShown(holder()), "up: no glow")
    stub.Advance(1)
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED")
    -- The client hands every button its aura again as a fight starts (UNIT_FLAGS).
    stub.AuraVisible(button(), false); stub.AuraVisible(button(), true); stub.RunTimers()
    T.falsy(Fx.GlowShown(holder()), "a fight starts with it up: no glow")
    stub.Advance(5)
    CW.Unaura("player", MARK_TOP); stub.AuraVisible(button(), false); stub.RunTimers()
    T.truthy(Fx.GlowShown(holder()), "taken off mid-fight: the reminder glows")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The reverse: Buff up Show, Buff missing Hide. Another druid's copy shows in the
-- fight as the client's own button, nothing of Daylight UI's over or under it.
T.test("cdm game: another druid's Mark of the Wild set to show only while up, in a fight (" .. shape .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("DRUID", MARK, MARK_RANKS)
    local id = CW.ID(MARK, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    local p = set.pieces[id]
    p.track, p.hideMissing, p.upGlow = "buff", true, true
    pass(AB)
    local h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    CW.Aura("player", MARK_TOP, { duration = 1800, sourceUnit = "party1" }); stub.RunTimers()
    stub.Advance(60)
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    T.eq(h.containers[1].c:GetAlpha(), 1, "the client's button can show")
    T.falsy(h.underBox and h.underBox:IsShown(), "no grayed icon")
    T.truthy(Fx.GlowShown(h), "up in a fight: its up glow")
    stub.Advance(1800); stub.RunTimers(); stub.RunTimers()
    T.falsy(Fx.GlowShown(h), "ran out: no glow round nothing")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- What a player can see of a frame: it and every frame it sits in shown, none
-- of them see-through. A client aura button only while the client gave it an aura.
local function onScreen(f)
    if type(f) ~= "table" then return false end
    if rawget(f, "__inAura") == f and not f.__auraShown then return false end
    while f do
        if not f:IsShown() or f:GetAlpha() <= 0 then return false end
        f = f:GetParent()
    end
    return true
end

-- The client's button of a holder's container on unit with filter, as the client
-- shows it for an aura there (the fake container doesn't match auras itself).
local function clientButton(h, unit, filter)
    for _, k in ipairs(h and h.containers or {}) do
        if k.unit == unit and k.filter == filter then return k.c.__groups.a.button end
    end
end

-- A player's shaman: Improved Stormstrike placed with Buff missing Hide, so it
-- shows only while its proc is up, or with Buff missing Show, so it waits grayed.
-- The game's row lists the passive talent (1223031) and its item never sees the
-- buff the talent procs (1238931), so it reads "down" all the time: as a bar the
-- piece was never drawn, as an icon the game's item drew it and never lit. In
-- town, in a dungeon and in a fight.
-- A warlock's Decimation (440870, its buff 440873) and a shaman's Flurry (16256,
-- its buff 16257) are rows of the same kind.
local STORM, SHADOW_BOLT = 17364, 686
for _, talent in ipairs({
    { "Improved Stormstrike", "SHAMAN", STORM, 1223031, 1238931 },
    { "Flurry", "SHAMAN", STORM, 16256, 16257 },
    { "Decimation", "WARLOCK", SHADOW_BOLT, 440870, 440873 },
}) do
local NAME, CLASS, SPELL, TALENT, BUFF = unpack(talent)
for _, shape in ipairs({ "icon", "bar" }) do
for _, missing in ipairs({ "Hide", "Show" }) do
T.test("cdm game: " .. NAME .. " with Buff missing " .. missing .. " shows its proc (" .. shape .. ")", function()
    stub.knownSpells = {}
    local DUI, AB, D, R, Fx = classWorld(CLASS, TALENT, { SPELL, TALENT })
    local id = CW.ID(TALENT, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    if missing == "Hide" then set.pieces[id].hideMissing = true else set.pieces[id].missing = true end
    pass(AB)
    local function holder()
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    end
    local function proc(on, where)
        local h = holder()
        T.truthy(h, where .. ": Daylight UI's holder draws it (drawn by " .. tostring(R.DrawnBy(id)) .. ")")
        if not h then return end
        T.truthy(h.ids[BUFF], where .. ": watching the buff the talent procs")
        if on then CW.Aura("player", BUFF, { duration = 10 }) else CW.Unaura("player", BUFF) end
        local btn = clientButton(h, "player", "HELPFUL|INCLUDE_NAME_PLATE_ONLY")
        stub.AuraVisible(btn, on); stub.RunTimers(); stub.RunTimers()
        T.eq(onScreen(btn), on, where .. (on and ": the proc is up: shown" or ": the proc ran out: gone"))
        local game = CW.Item(id)
        T.falsy(game and onScreen(game), where .. ": the game's item stays out of sight")
        if not on then
            -- Show keeps the grayed icon, or the empty bar, in its spot; Hide leaves nothing.
            local kept = shape == "bar" and h.under or h.underBox
            local waits = kept ~= nil and onScreen(kept) and (shape == "bar" or (h.underAlpha or 1) > 0)
            T.eq(waits, missing == "Show", where .. ": waiting in its spot")
        end
    end
    proc(true, "town")
    proc(false, "town")
    stub.SetRestriction("Map", true); stub.RunTimers()
    proc(true, "dungeon")
    proc(false, "dungeon")
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    proc(true, "dungeon fight")
    proc(false, "dungeon fight")
    stub.LeaveCombat(); stub.SetRestriction("Map", false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end
end

-- A player's mage: Polymorph set to Buff only, Buff missing Hide, so its bar shows
-- the time left on the sheep. Icon or bar alike, while the sheep is your target,
-- after you target something else, and in a fight.
local POLY, POLY_3 = 118, 12825
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Polymorph set to show only while up shows the sheep's time (" .. shape .. ")", function()
    stub.knownSpells = {}
    local DUI, AB, D, R, Fx = classWorld("MAGE", POLY, { POLY, 12824, POLY_3 })
    local id = CW.ID(POLY, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    local p = set.pieces[id]
    p.track, p.hideMissing = "buff", true
    T.truthy(D.SetChainValue(set, id, "collapse", false))
    pass(AB)
    local h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    T.truthy(h, "Daylight UI's holder draws it (drawn by " .. tostring(R.DrawnBy(id)) .. ")")
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    CW.Aura("target", POLY_3, { harmful = true, duration = 40 })
    local btn = clientButton(h, "target", "HARMFUL|PLAYER")
    T.truthy(btn, "watching your debuffs on the target")
    stub.AuraVisible(btn, true); stub.RunTimers(); stub.RunTimers()
    T.truthy(onScreen(btn), "the sheep is your target: its time shows")
    T.truthy(onScreen(pieceFrame(id)), "in its spot")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The same mage casting Polymorph on the mob under the mouse, with another one
-- targeted. Polymorph also leaves a timer aura on the mage, kept off the buff frames
-- (the row links it: 1324187 for rank 3). The game's item asks for those auras too
-- (INCLUDE_NAME_PLATE_ONLY), so the icon counts down whatever is targeted. The bar is
-- Daylight UI's own and has to ask for them as well.
local POLY_TIMER = 1324187
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Polymorph on a mob that isn't your target shows its time (" .. shape .. ")", function()
    local shows = require("aura_rules")
    stub.knownSpells = {}
    stub.neverSecretAuras = {}
    local row
    for _, r in ipairs(CW.Catalogue()) do
        if r.spell == POLY and r.category == BUFFS then row = r.id end
    end
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "MAGE", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        for _, s in ipairs({ POLY, 12824, POLY_3 }) do stub.knownSpells[s] = true end
        -- The row names the rank you know, so the game's own item can draw the icon.
        CW.Install({ with = POLY, known = { POLY, 12824, POLY_3 }, showAll = true, info = { [row] = { spellID = POLY_3 } } })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local D, R = AB.CdmData, AB.CdmRows
    local set = D.Current()
    D.AddPiece(set, row, shape, 0, 0)
    set.pieces[row].track, set.pieces[row].hideMissing = "buff", true
    T.truthy(D.SetChainValue(set, row, "collapse", false))
    pass(AB)
    CW.Aura("player", POLY_TIMER, { duration = 40, nameplateOnly = true })
    stub.RunTimers()
    local item = CW.Item(row)
    T.truthy(item and item.isActive, "the game's item sees the timer")
    if shape == "icon" then
        T.eq(R.DrawnBy(row), "game")
        T.truthy(onScreen(item), "the icon counts down")
    else
        local h = AB.CdmBars.AuraFrame(row)
        T.truthy(h and h:IsShown(), "Daylight UI's bar draws it")
        local timer = { spellId = POLY_TIMER, mine = true, fromPlayer = true, duration = 40, nameplateOnly = true }
        local seen = false
        for _, k in ipairs(h.containers) do
            if k.unit == "player" and shows(k.c.__groups.a, { canAssist = true, groupMember = true }, timer) then seen = true end
        end
        T.truthy(seen, "the bar takes the timer aura on you, as the game's item does")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The client updates each button once as it makes it, with no aura yet, which hides it
-- (CreateFrame in Blizzard_AuraContainerFrameProviders.lua, then ApplyVisibility). The
-- fake container leaves them shown.
local function clearButtons(h)
    for _, k in ipairs(h.containers) do
        for _, btn in ipairs(k.c.__groups.a.buttons) do stub.AuraVisible(btn, false) end
    end
end

-- With the sheep as your target both are there at once: the timer on you and the debuff
-- on it. They share one spot, so only one may draw, in whatever order they come and go,
-- in a fight too. The icon here is Daylight UI's own (its row doesn't name rank 3), and
-- the clock is the time it lays over the game's bar.
for _, shape in ipairs({ "icon", "bar", "clock" }) do
T.test("cdm game: a sheep that is your target shows one time, not two (" .. shape .. ")", function()
    stub.knownSpells = {}
    local DUI, AB, D = classWorld("MAGE", POLY, { POLY, 12824, POLY_3 })
    local id = CW.ID(POLY, BUFFS)
    local h
    if shape == "clock" then
        -- The clock's own holder, as BuffBars makes one for a game bar.
        local item = CreateFrame("Frame", nil, BuffBarCooldownViewer)
        item.cooldownID = id
        item.Bar = CreateFrame("StatusBar", nil, item)
        item.Bar.Duration = item.Bar:CreateFontString()
        local each = AB.Cooldowns.EachItem
        AB.Cooldowns.EachItem = function(v, fn) if v == BuffBarCooldownViewer then fn(item) end end
        AB.BuffBars.SyncClocks()
        AB.Cooldowns.EachItem = each
        h = AB.BuffBars.Clock(id)
    else
        local set = D.Current()
        D.AddPiece(set, id, shape, 0, 0)
        set.pieces[id].track, set.pieces[id].hideMissing = "buff", true
        T.truthy(D.SetChainValue(set, id, "collapse", false))
        pass(AB)
        h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    end
    T.truthy(h, "Daylight UI draws it")
    local you = clientButton(h, "player", "HELPFUL|INCLUDE_NAME_PLATE_ONLY")
    local mob = clientButton(h, "target", "HARMFUL|PLAYER")
    T.truthy(you and mob, "watching you and your target")
    clearButtons(h)
    local function drawn(btn) return btn:IsShown() and btn:GetParent():GetAlpha() > 0 end
    local function expect(onYou, onMob, what)
        T.eq(drawn(you), onYou, what .. ": the timer on you")
        T.eq(drawn(mob), onMob, what .. ": the debuff on your target")
    end
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    stub.AuraVisible(mob, true); stub.RunTimers()
    expect(false, true, "the debuff alone")
    stub.AuraVisible(you, true); stub.RunTimers()
    expect(true, false, "both")
    stub.AuraVisible(mob, false); stub.RunTimers()
    expect(true, false, "another target")
    stub.AuraVisible(mob, true); stub.RunTimers()
    expect(true, false, "back on the sheep")
    stub.AuraVisible(you, false); stub.RunTimers()
    expect(false, true, "the timer gone first")
    stub.LeaveCombat()
    if shape == "icon" then
        AB.CdmAuras.SetHideUp(h, true)
        expect(false, false, "Buff up set to Hide")
        AB.CdmAuras.SetHideUp(h, false)
        expect(false, true, "and back to Show")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- Hiding the debuff's time for a timer that isn't on you would be worse than two times.
-- Only the target has the aura here, around everything that could leave a wrong answer
-- behind: a timer on you that came and went, one whose end was never told, the piece
-- hidden meanwhile, the holder set up again, and the end of the fight. A debuff with no
-- timer on you (Moonfire) is never hidden, whatever a button on you says.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a debuff only your target has always shows its time (" .. shape .. ")", function()
    stub.knownSpells = {}
    local DUI, AB, D = classWorld("MAGE", POLY, { POLY, 12824, POLY_3 })
    local id = CW.ID(POLY, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    set.pieces[id].track, set.pieces[id].hideMissing = "buff", true
    T.truthy(D.SetChainValue(set, id, "collapse", false))
    pass(AB)
    local h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    local you, mob
    local function buttons()
        you = clientButton(h, "player", "HELPFUL|INCLUDE_NAME_PLATE_ONLY")
        mob = clientButton(h, "target", "HARMFUL|PLAYER")
        clearButtons(h)
    end
    local function sheep(what)
        stub.AuraVisible(mob, false); stub.AuraVisible(mob, true); stub.RunTimers()
        T.truthy(mob:IsShown() and mob:GetParent():GetAlpha() == 1, what)
    end
    -- The button on you loses its aura and its animation never says so.
    local function silentEnd() you.__auraShown = false; rawset(you, "__shown", false) end
    buttons()
    sheep("never one on you")
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    sheep("in a fight")
    stub.AuraVisible(you, true); stub.RunTimers()
    T.eq(mob:GetParent():GetAlpha(), 0, "one on you takes the spot")
    stub.AuraVisible(you, false); stub.RunTimers()
    sheep("the one on you came and went")
    stub.AuraVisible(you, true); stub.RunTimers()
    silentEnd()
    stub.Advance(56)
    sheep("its end was never told: it can't last much longer than its 50 seconds")
    stub.AuraVisible(you, true); stub.RunTimers()
    h:Hide(); silentEnd(); h:Show()
    sheep("the piece was hidden while it ran out")
    stub.AuraVisible(you, true); stub.RunTimers()
    silentEnd()
    stub.LeaveCombat(); stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    T.truthy(mob:IsShown() and mob:GetParent():GetAlpha() == 1, "the fight over and nothing on you")
    CW.Aura("player", 1324188, { duration = 30 })
    stub.AuraVisible(you, true); stub.RunTimers()
    stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    T.eq(mob:GetParent():GetAlpha(), 0, "one really on you keeps the spot")
    CW.Unaura("player", 1324188)
    AB.CdmAuras.Setup(h, id)
    buttons()
    sheep("set up again after the fight")
    stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    sheep("the next fight")
    stub.LeaveCombat(); stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    T.truthy(mob:IsShown() and mob:GetParent():GetAlpha() == 1, "still there as the fight ends")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

T.test("cdm game: a debuff with no timer on you is never hidden for a button on you", function()
    stub.knownSpells = {}
    local MOONFIRE = 8921
    local DUI, AB = classWorld("DRUID", MOONFIRE, { MOONFIRE })
    local id = CW.ID(MOONFIRE, BUFFS) or CW.ID(MOONFIRE, UTILITY) or CW.ID(MOONFIRE, ESSENTIAL)
    T.truthy(id, "the game has a row for it")
    local h = CreateFrame("Frame", nil, UIParent)
    h.size = 30
    AB.CdmAuras.Setup(h, id)
    local you = clientButton(h, "player", "HELPFUL|INCLUDE_NAME_PLATE_ONLY")
    local mob = clientButton(h, "target", "HARMFUL|PLAYER")
    T.truthy(you and mob, "watching you and your target")
    clearButtons(h)
    stub.AuraVisible(mob, true); stub.AuraVisible(you, true); stub.RunTimers()
    T.eq(mob:GetParent():GetAlpha(), 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's priest: Prayer of Mending placed as an icon showed no cooldown while
-- the action bar showed it at 9 s. Daylight UI draws this spell itself (its buff
-- holds a count), and its icon kept timing whatever rank the game's row named when
-- the icon was made. Here the row names rank 2 at first; rank 3 is trained, the
-- row moves to it, and rank 3 is what the bars cast. As set out of the box and
-- with What it shows on Cooldown, as an icon and as a bar.
local POM, POM_2, POM_3 = 401859, 1240826, 1240827
for _, shape in ipairs({ "icon", "bar" }) do
for _, track in ipairs({ "default", "cooldown" }) do
T.test("cdm game: Prayer of Mending times the rank you cast after training it (" .. shape .. ", " .. track .. ")", function()
    stub.neverSecretAuras = {}
    stub.knownSpells = {}
    local opts = { with = POM, known = { POM, POM_2 }, showAll = true, info = {} }
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "PRIEST", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        for _, s in ipairs(opts.known) do stub.knownSpells[s] = true end
        CW.Install(opts)
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local D = AB.CdmData
    local id = CW.ID(POM, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    if track == "cooldown" then set.pieces[id].track = "cooldown" end
    pass(AB)
    T.eq(AB.CdmData.Info(id).spellID, POM_2, "the row names the rank you know")
    -- Trained: the row now names rank 3, the one the bars cast.
    stub.knownSpells[POM_3] = true
    opts.info[id] = { spellID = POM_3 }
    stub.FireEvent("LEARNED_SPELL_IN_SKILL_LINE", POM_3)
    stub.FireEvent("SPELLS_CHANGED")
    pass(AB)
    local asked = {}
    C_Spell.GetSpellCooldownDuration = function(s)
        asked[s] = true
        return CW.cooldowns[s] and { s = s } or nil
    end
    CW.Cooldown(POM_3, 10)
    stub.RunTimers()
    local f = shape == "bar" and (AB.CdmBars.CooldownFrame(id) or AB.CdmBars.AuraFrame(id)) or AB.CdmOwn.Frame(id)
    T.truthy(f, "Daylight UI draws it (drawn by " .. tostring(AB.CdmRows.DrawnBy(id)) .. ")")
    if not f then return end
    T.eq(f.cooldownInfo.spellID, POM_3, "timed by the rank the bars cast")
    if shape == "icon" then T.truthy(asked[POM_3], "asks for rank 3's cooldown") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end

-- Seal of Righteousness with Seal of the Crusader hooked below it and Slide over on.
-- The game has one Seals item for every seal, so with either one up both pieces took
-- it as theirs, and the one that was down kept its spot.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a seal that's down gives its spot up while another seal lights the game's Seals item (" .. shape .. ")", function()
    local SOR, SOTC, ROW = 20154, 21082, 1323522
    local DUI, AB, D, R = classWorld("PALADIN", ROW, { SOR, SOTC, ROW })
    local set = D.Current()
    local a, b = "s" .. SOR, "s" .. SOTC
    D.AddPiece(set, a, shape, 0, 0)
    D.AddPiece(set, b, shape, 0, -96)
    T.truthy(D.Hook(set, b, a, "down"))
    D.SetTrack(set, a, "aura"); D.SetTrack(set, b, "aura")
    T.truthy(D.SetChainValue(set, a, "collapse", true))
    pass(AB)
    local spot = { [a] = D.Layout(set)[a].y, [b] = D.Layout(set)[b].y }
    T.truthy(spot[a] ~= spot[b], "one below the other")
    local function button(id)
        local h = shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
        return h.containers[1].c.__groups.a.button
    end
    local function on(id, sid)
        CW.Aura("player", sid, { duration = 30 })
        stub.AuraVisible(button(id), true); stub.RunTimers()
    end
    local function off(id, sid)
        CW.Unaura("player", sid)
        stub.AuraVisible(button(id), false); stub.RunTimers()
    end
    local function lit() return CW.Item(CW.ID(ROW, BUFFS)).isActive end
    local function check(what)
        on(b, SOTC)
        T.eq(lit(), true, what .. ": the game's Seals item is lit")
        T.eq(pieceFrame(b).goalY, spot[a], what .. ": Crusader alone takes the first spot")
        -- The swap: the new seal lands as the old one goes, the item lit throughout.
        on(a, SOR); off(b, SOTC)
        T.eq(lit(), true, what .. ": still lit")
        T.eq(pieceFrame(a).goalY, spot[a], what .. ": Righteousness in the first spot")
        on(b, SOTC); off(a, SOR)
        T.eq(pieceFrame(b).goalY, spot[a], what .. ": back to Crusader, first spot again")
        off(b, SOTC)
    end
    check("out of a fight")
    stub.EnterCombat(); stub.RunTimers()
    check("in a fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The client draws a bar's fill to the nearest whole pixel, so a long buff's bar
-- ticked along a pixel at a time however smooth its value was (a player's video).
T.test("cdm bars: Smooth bars lets a bar's fill move by less than a pixel, aura and cooldown bars", function()
    local DUI, AB, D = classWorld("PALADIN", 20154, { 20154, 853 })
    DUI.DB.General().motion = true
    local set = D.Current()
    D.AddPiece(set, "s20154", "bar", 0, 0)
    D.SetTrack(set, "s20154", "aura")
    D.AddPiece(set, "s853", "bar", 0, -96)
    D.SetTrack(set, "s853", "cooldown")
    pass(AB)
    local h, f = AB.CdmBars.AuraFrame("s20154"), AB.CdmBars.CooldownFrame("s853")
    T.truthy(h and f, "both bars are there")
    local btn = h.containers[1].c.__groups.a.button
    local function snapped(bar) return bar:GetStatusBarTexture().__snap end
    T.eq(snapped(h.parts[btn].bar), false, "the aura bar")
    T.eq(snapped(f.Bar), false, "the cooldown bar")
    DUI.DB.General().smoothBars = false
    DUI:NotifyStyleChanged(); stub.RunTimers(); pass(AB)
    T.eq(snapped(h.parts[btn].bar), true, "Smooth bars off: whole pixels again")
    T.eq(snapped(f.Bar), true)
    DUI.DB.General().smoothBars = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Three player videos: in a fight the client's button comes up for a new buff without
-- playing its shown animation, so a seal cast mid-fight read as down, gave up its
-- spot and the bar below landed on it.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: a seal cast in a fight keeps its spot though its button says nothing (" .. shape .. ")", function()
    local SOR, SOTC, REDOUBT, ROW = 20154, 21082, 20128, 1323522
    local DUI, AB, D = classWorld("PALADIN", ROW, { SOR, SOTC, REDOUBT, ROW })
    local set = D.Current()
    local a, b, c = "s" .. SOR, "s" .. SOTC, "s" .. REDOUBT
    for i, id in ipairs({ a, b, c }) do D.AddPiece(set, id, shape, 0, (1 - i) * 96) end
    T.truthy(D.Hook(set, b, a, "down")); T.truthy(D.Hook(set, c, b, "down"))
    for _, id in ipairs({ a, b, c }) do D.SetTrack(set, id, "aura") end
    T.truthy(D.SetChainValue(set, a, "collapse", true))
    pass(AB)
    local top, under = D.Layout(set)[a].y, D.Layout(set)[b].y
    local function cast(sid)
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", sid)
        CW.Unaura("player", sid == SOR and SOTC or SOR)
        CW.Aura("player", sid, { duration = 30 }); stub.RunTimers()
    end
    stub.EnterCombat(); stub.RunTimers(); pass(AB)
    cast(SOR)
    T.eq(pieceFrame(a).goalY, top, "Righteousness in the first spot")
    T.truthy(pieceFrame(c).goalY < top - 10, "Redoubt below it, not on it")
    cast(SOTC)
    T.eq(pieceFrame(b).goalY, top, "the swap: Crusader takes the first spot")
    T.truthy(pieceFrame(c).goalY < top - 10, "Redoubt still below")
    cast(SOTC)
    T.truthy(pieceFrame(c).goalY < top - 10, "cast again: still below")
    CW.Unaura("player", SOTC); stub.RunTimers()
    T.eq(pieceFrame(c).goalY, top, "no seal at all: Redoubt slides up")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- With the game's Seals item not there to ask: your own cast says the seal is up.
T.test("cdm game: a buff of your own cast in a fight is up with no game item to ask (" .. shape .. ")", function()
    local SOR, SOTC, ROW = 20154, 21082, 1323522
    local DUI, AB, D = classWorld("PALADIN", ROW, { SOR, SOTC, ROW }, true)
    local set = D.Current()
    local a, b = "s" .. SOR, "s" .. SOTC
    D.AddPiece(set, a, shape, 0, 0); D.AddPiece(set, b, shape, 0, -96)
    T.truthy(D.Hook(set, b, a, "down"))
    D.SetTrack(set, a, "aura"); D.SetTrack(set, b, "aura")
    T.truthy(D.SetChainValue(set, a, "collapse", true))
    pass(AB)
    local top, under = D.Layout(set)[a].y, D.Layout(set)[b].y
    CW.Aura("player", SOTC, { duration = 30 }); stub.RunTimers()
    T.eq(pieceFrame(b).goalY, top, "out of a fight: Crusader alone, in the first spot")
    stub.EnterCombat(); stub.RunTimers(); pass(AB)
    T.eq(pieceFrame(b).goalY, top, "a fight starting moves nothing")
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", SOR); stub.RunTimers()
    T.eq(pieceFrame(b).goalY, under, "Righteousness cast: Crusader is off its spot")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- A player's orc: Blood Fury first in a group with Slide over, shown only while its
-- buff is up, left its spot empty for the rest of the fight. The game files it as a
-- cooldown alone, so no buff item answers for it, its button can stay silent in a
-- fight, and a buff cast only in fights has never been read for its length.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Blood Fury cast in a fight gives its spot up when it runs out (" .. shape .. ")", function()
    local FURY, COIL = 20572, 6789
    stub.knownSpells = {}
    local DUI, AB, D = classWorld("WARLOCK", FURY, { FURY, COIL }, true)
    local set = D.Current()
    local a, b = CW.ID(FURY, UTILITY), AB.CdmCustom.KeyOfSpell(COIL)
    T.isnil(CW.ID(FURY, BUFFS), "the game has no buff row for it")
    D.AddPiece(set, a, shape, 0, 0); D.AddPiece(set, b, shape, 0, -96)
    T.truthy(D.Hook(set, b, a, "down"))
    set.pieces[a].track, set.pieces[a].hideMissing = "buff", true
    D.SetTrack(set, b, "cooldown")
    T.truthy(D.SetChainValue(set, a, "collapse", true))
    pass(AB)
    local top, under = D.Layout(set)[a].y, D.Layout(set)[b].y
    T.truthy(under < top - 10, "two spots")
    T.eq(pieceFrame(b).goalY, top, "not up: the next one has the first spot")
    stub.EnterCombat(); stub.RunTimers(); pass(AB)
    for i = 1, 2 do
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. i, FURY)
        CW.Aura("player", FURY, { duration = 15 }); stub.RunTimers()
        T.eq(pieceFrame(b).goalY, under, "cast " .. i .. ": the next one makes room")
        stub.Advance(10); stub.RunTimers(); pass(AB)
        T.eq(pieceFrame(b).goalY, under, "cast " .. i .. ": still up, still room")
        stub.Advance(6)
        CW.Unaura("player", FURY); stub.RunTimers(); stub.RunTimers()
        T.eq(pieceFrame(b).goalY, top, "cast " .. i .. " ran out: no gap left")
        stub.Advance(104)
    end
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- "Hide while buff is up" did nothing on an icon the game's Tracked Buffs row draws:
-- the game marks an aura's time only on its cooldown icons, and paints a buff icon's
-- sweep in the plain cooldown shade.
T.test("cdm game: Hide while buff is up takes the sweep off the game's buff icon", function()
    local DUI, AB, D, R = world()
    local id = CW.ID(WALL, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    set.pieces[id].track = "buff"
    pass(AB)
    CW.Aura("player", WALL, { duration = 10 }); stub.RunTimers()
    T.eq(R.DrawnBy(id), "game", "the game's own icon draws it")
    local cd = CW.Item(id).Cooldown
    T.truthy(cd.__swipeColor[4] > 0, "the game's shade while the option is off")
    T.truthy(D.SetSpellValue(set, id, "noDurationSwipe", true)); pass(AB)
    T.eq(cd.__swipeColor[4], 0, "switched on: no sweep")
    CW.Unaura("player", WALL); stub.RunTimers()
    stub.EnterCombat(); stub.RunTimers()
    CW.Aura("player", WALL, { duration = 10 }); stub.RunTimers()
    T.eq(cd.__swipeColor[4], 0, "up again in a fight, painted by the game: still none")
    stub.LeaveCombat(); stub.RunTimers()
    D.SetSpellValue(set, id, "noDurationSwipe", false); pass(AB)
    T.truthy(cd.__swipeColor[4] > 0, "switched off: the sweep is back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The piece for any seal still takes that one item as its word.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: the Seal piece is up while any seal is (" .. shape .. ")", function()
    local SOR, SOTC, ROW = 20154, 21082, 1323522
    local DUI, AB, D, R, Fx = classWorld("PALADIN", ROW, { SOR, SOTC, ROW })
    local set = D.Current()
    D.AddPiece(set, "seal", shape, 0, 0)
    set.pieces.seal.missingGlow = true
    pass(AB)
    local h = shape == "bar" and AB.CdmBars.AuraFrame("seal") or AB.CdmAuras.Frame("seal")
    T.truthy(Fx.GlowShown(h), "no seal up: the missing glow")
    for _, sid in ipairs({ SOR, SOTC }) do
        CW.Aura("player", sid); stub.RunTimers()
        T.falsy(Fx.GlowShown(h), sid .. " up: no glow")
        CW.Unaura("player", sid); stub.RunTimers()
        T.truthy(Fx.GlowShown(h), sid .. " gone: the glow again")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- A player's paladin: the game's Seals row placed as a bar read "Seal of the
-- Crusader" whichever seal was up, while the client's icon over it showed the real
-- one. The row links every seal, and the bar took the first linked seal's name. A
-- row linking several spells (Seals, Curses, Aspects) is none of them: it keeps
-- its own spell, as the game's settings name it. A row linking one spell's ranks
-- (Vanish) still times the rank you know.
local SEALS, CRUSADER, COMMAND, RIGHTEOUS = 1323522, 21082, 20375, 20154
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: the Seals row is named and timed as Seals, not the first seal it links (" .. shape .. ")", function()
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "PALADIN", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        stub.knownSpells = { [SEALS] = true, [CRUSADER] = true, [COMMAND] = true, [RIGHTEOUS] = true }
        stub.spells = { [SEALS] = { name = "Seals" }, [CRUSADER] = { name = "Seal of the Crusader" },
                        [COMMAND] = { name = "Seal of Command" }, [RIGHTEOUS] = { name = "Seal of Righteousness" } }
        CW.Install({ with = SEALS, known = { RIGHTEOUS, CRUSADER, COMMAND, SEALS }, showAll = true })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local D = AB.CdmData
    local id = CW.ID(SEALS, ESSENTIAL)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    pass(AB)
    T.eq(AB.CdmOwn.TimedSpell(id), SEALS, "the row's own spell, not Seal of the Crusader's rank")
    if shape == "bar" then
        local f = AB.CdmBars.AuraFrame(id) or AB.CdmBars.CooldownFrame(id)
        T.truthy(f, "Daylight UI draws it (drawn by " .. tostring(AB.CdmRows.DrawnBy(id)) .. ")")
        if not f then return end
        T.eq(f.Bar.Name:GetText(), "Seals", "named as the game names the row")
        T.eq(f.cooldownInfo.spellID, SEALS)
    end
    stub.knownSpells = {}
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

T.test("cdm game: a row linking one spell's ranks still times the rank you know (Vanish)", function()
    local VANISH_ROW, VANISH_1, VANISH_2 = 11327, 1856, 1857
    stub.neverSecretAuras = {}
    local opts = { with = VANISH_ROW, known = { VANISH_1, VANISH_2 }, showAll = true, info = {} }
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "ROGUE", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        stub.knownSpells = { [VANISH_1] = true, [VANISH_2] = true }
        CW.Install(opts)
    end })
    stub.RunTimers()
    local AB = stub.actionbars
    local id = CW.ID(VANISH_ROW, UTILITY)
    T.truthy(id, "the game's Vanish row")
    -- The row names its buff's spell, in no family of its own: only its links
    -- (Vanish's ranks and its buffs) say which spell it is.
    opts.info[id] = { spellID = VANISH_ROW }
    stub.FireEvent("SPELLS_CHANGED")
    pass(AB)
    T.eq(AB.CdmData.Info(id).spellID, VANISH_ROW)
    T.eq(AB.CdmOwn.TimedSpell(id), VANISH_2, "the highest Vanish rank you know")
    stub.knownSpells = {}
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's paladin: Devotion Aura and Righteous Fury placed as reminders, Buff up
-- Hide, so each shows only while its buff is missing. With both buffs up they
-- stayed on screen in town, recast or not. The game's buff row set to show only in
-- a fight has no icon to ask out of one, and there the aura itself is read; that
-- held only for buffs Daylight UI switched on itself, not ones the player had put
-- in the row in the game's own settings. Row always shown, set to In combat with
-- the buffs put there by hand, and switched on by Daylight UI.
local FURY = 25780
for _, shape in ipairs({ "icon", "bar" }) do
for _, how in ipairs({ "Hide", "Hide+Show missing", "Buff only+Hide+Show missing" }) do
for _, viewer in ipairs({ "Always", "InCombat, by hand", "InCombat, switched" }) do
T.test("cdm game: Devotion Aura and Righteous Fury with Buff up Hide go while up (" .. shape .. ", " .. how .. ", game's buffs " .. viewer .. ")", function()
    local DUI, AB, D, R, Fx = classWorld("PALADIN", DEVOTION, { DEVOTION, FURY })
    local set = D.Current()
    local ids = { CW.ID(DEVOTION, BUFFS), CW.ID(FURY, BUFFS) }
    -- The game's layout in use (its saved string, faked behind the public calls):
    -- the player put both buffs in the Tracked Buffs row in the game's settings.
    local kept = { C_EncodingUtil = rawget(_G, "C_EncodingUtil"), C_SpecializationInfo = rawget(_G, "C_SpecializationInfo") }
    local layouts = { [1] = { {}, { [BUFFS] = { ids[1], ids[2] } } } }
    local saved = { 5, { [21] = 1 }, { [21] = layouts }, { [1] = "Paladin" } }
    _G.C_SpecializationInfo = { GetSpecialization = function() return 1 end }
    _G.C_EncodingUtil = {
        DecodeBase64 = function(s) return s end, DecompressString = function(s) return s end,
        DeserializeCBOR = function() return saved end,
        EncodeBase64 = function(s) return s end, CompressString = function(s) return s end,
        SerializeCBOR = function() return "" end,
    }
    C_CooldownViewer.GetLayoutData = function() return "1|layout" end
    -- Daylight UI switched them on: the same layout, and its own record of it.
    if viewer == "InCombat, switched" then DUI.DB.Character().cdmSwitched = { [ids[1]] = BUFFS, [ids[2]] = BUFFS } end
    local inCombat = viewer ~= "Always"
    CW.Setting("BuffIconCooldownViewer", "VisibleSetting", Enum.CooldownViewerVisibleSetting[inCombat and "InCombat" or "Always"])
    for i, id in ipairs(ids) do
        D.AddPiece(set, id, shape, (i - 1) * 60, 0)
        local p = set.pieces[id]
        p.hideActive = true
        if how ~= "Hide" then p.missing = true end
        if how == "Buff only+Hide+Show missing" then p.track = "buff" end
    end
    pass(AB)
    local function holder(id)
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    end
    -- What a player sees of a piece: the game's item, or the client's button,
    -- the grayed icon or the empty bar kept in its spot.
    local function seen(id)
        if not onScreen(pieceFrame(id)) then return false end
        local drawn = R.DrawnBy(id)
        if drawn == "game" then return onScreen(CW.Item(id)) end
        if drawn == "stand-in" then return onScreen(AB.CdmOwn.PlaceholderFrame(id, shape)) end
        local h = holder(id)
        if not h then return true end
        for _, k in ipairs(h.containers or {}) do
            if onScreen(k.c.__groups.a.button) then return true end
        end
        if shape == "bar" then return h.under ~= nil and onScreen(h.under) and not h.bare end
        return h.underBox ~= nil and onScreen(h.underBox) and (h.underAlpha or 1) > 0
    end
    local function up(id, sid, on)
        if on then CW.Aura("player", sid, { duration = sid == FURY and 1800 or 0 }) else CW.Unaura("player", sid) end
        for _, k in ipairs(holder(id) and holder(id).containers or {}) do
            if k.unit == "player" then stub.AuraVisible(k.c.__groups.a.button, on) end
        end
        stub.RunTimers(); stub.RunTimers()
    end
    for _, where in ipairs({ "town", "fight" }) do
        if where == "fight" then
            stub.EnterCombat(); stub.FireEvent("PLAYER_REGEN_DISABLED")
            stub.FireEvent("PLAYER_IN_COMBAT_CHANGED", true); stub.RunTimers()
        end
        for i, id in ipairs(ids) do
            local sid = i == 1 and DEVOTION or FURY
            up(id, sid, true)
            T.falsy(seen(id), where .. ": " .. sid .. " up: hidden (drawn by " .. tostring(R.DrawnBy(id)) .. ")")
            up(id, sid, false)
            if how ~= "Hide" then T.truthy(seen(id), where .. ": " .. sid .. " missing: shown") end
            up(id, sid, true)
            T.falsy(seen(id), where .. ": " .. sid .. " cast again: hidden")
        end
    end
    stub.LeaveCombat(); stub.FireEvent("PLAYER_IN_COMBAT_CHANGED", false); stub.RunTimers()
    _G.C_EncodingUtil, _G.C_SpecializationInfo = kept.C_EncodingUtil, kept.C_SpecializationInfo
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end
end

-- The same paladin puts Devotion Aura in the game's In combat buff row later, in
-- the game's own settings, without a reload. Its Buff up Hide must hold from then.
for _, shape in ipairs({ "icon", "bar" }) do
T.test("cdm game: Devotion Aura put in the game's buff row mid-session still goes while up (" .. shape .. ")", function()
    local DUI, AB, D, R = classWorld("PALADIN", DEVOTION, { DEVOTION, FURY })
    local set = D.Current()
    local ids = { CW.ID(DEVOTION, BUFFS), CW.ID(FURY, BUFFS) }
    local kept = { C_EncodingUtil = rawget(_G, "C_EncodingUtil"), C_SpecializationInfo = rawget(_G, "C_SpecializationInfo") }
    local row = { ids[2] }
    local saved = { 5, { [21] = 1 }, { [21] = { [1] = { {}, { [BUFFS] = row } } } }, { [1] = "Paladin" } }
    _G.C_SpecializationInfo = { GetSpecialization = function() return 1 end }
    _G.C_EncodingUtil = {
        DecodeBase64 = function(s) return s end, DecompressString = function(s) return s end,
        DeserializeCBOR = function() return saved end,
        EncodeBase64 = function(s) return s end, CompressString = function(s) return s end,
        SerializeCBOR = function() return "" end,
    }
    C_CooldownViewer.GetLayoutData = function() return "1|layout" end
    CW.Setting("BuffIconCooldownViewer", "VisibleSetting", Enum.CooldownViewerVisibleSetting.InCombat)
    for i, id in ipairs(ids) do
        D.AddPiece(set, id, shape, (i - 1) * 60, 0)
        set.pieces[id].hideActive = true
    end
    pass(AB)
    local function holder(id)
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmAuras.Frame(id)
    end
    local function shown(id)
        if not onScreen(pieceFrame(id)) then return false end
        local drawn = R.DrawnBy(id)
        if drawn == "game" then return onScreen(CW.Item(id)) end
        if drawn == "stand-in" then return onScreen(AB.CdmOwn.PlaceholderFrame(id, shape)) end
        local h = holder(id)
        if not h then return true end
        for _, k in ipairs(h.containers or {}) do
            if onScreen(k.c.__groups.a.button) then return true end
        end
        if shape == "bar" then return h.under ~= nil and onScreen(h.under) and not h.bare end
        return h.underBox ~= nil and onScreen(h.underBox) and (h.underAlpha or 1) > 0
    end
    -- In the game's settings: Devotion Aura dragged into the row.
    row[2] = ids[1]
    EventRegistry:TriggerEvent("CooldownViewerSettings.OnDataChanged")
    stub.RunTimers(); stub.RunTimers()
    CW.Aura("player", DEVOTION, { duration = 0 })
    for _, k in ipairs(holder(ids[1]) and holder(ids[1]).containers or {}) do
        if k.unit == "player" then stub.AuraVisible(k.c.__groups.a.button, true) end
    end
    stub.RunTimers(); stub.RunTimers()
    T.falsy(shown(ids[1]), "up: hidden (drawn by " .. tostring(R.DrawnBy(ids[1])) .. ")")
    _G.C_EncodingUtil, _G.C_SpecializationInfo = kept.C_EncodingUtil, kept.C_SpecializationInfo
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

-- The game's out-of-range tint is a square of its own over the icon.
T.test("cdm game: the out-of-range tint takes the icon's shape", function()
    local DUI, AB, D = world()
    local id = CW.ID(REND, ESSENTIAL)
    D.AddPiece(D.Current(), id, "icon", 0, 0)
    DUI:Set("ActionBars", "barLooks.cdm.shape", "hexagon")
    pass(AB)
    local item = CW.Item(id)
    local tint = item:GetOutOfRangeTexture()
    T.eq(#(tint.__masks or {}), 1, "cut to the hexagon")
    T.eq(tint.__masks[1], item.Icon.__masks[1], "by the icon's own mask")
    DUI:Set("ActionBars", "barLooks.cdm.shape", "square")
    pass(AB)
    T.eq(#tint.__masks, 0, "square again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Procs on icons with keybinds on: Hot Streak shows Pyroblast's key. The row is the
-- talent (400624), linked to the buff (400625).
local HOTSTREAK, PYRO = 400624, 11366
local function mage()
    local DUI, AB, D = classWorld("MAGE", HOTSTREAK, { HOTSTREAK, PYRO })
    C_Spell.GetSpellName = function(id) return ({ [HOTSTREAK] = "Hot Streak", [PYRO] = "Pyroblast", [18809] = "Pyroblast" })[id] end
    C_Spell.GetSpellTexture = function(id) return id end
    -- The bar holds the highest rank; the name finds it.
    stub.slots[2] = { texture = "t", spellID = 18809 }
    stub.bindings["ACTIONBUTTON2"] = { "Q" }
    AB.Keys.OnEvent("UPDATE_BINDINGS"); stub.RunTimers()
    local id = CW.ID(HOTSTREAK, BUFFS)
    D.AddPiece(D.Current(), id, "icon", 0, 0)
    pass(AB)
    CW.Aura("player", 400625); stub.RunTimers()
    local function key()
        local l = AB.Cooldowns.KeyLabel(CW.Item(id))
        return l and l:IsShown() and l.text:GetText() or nil
    end
    local function asking()
        local spec = DUI.Widgets.Asking()
        return spec ~= nil and spec.key == AB.CdmOwn.OFFER_KEY
    end
    return DUI, AB, D, id, key, asking
end

T.test("cdm game: a new profile's Hot Streak shows Pyroblast's key, and nobody is asked", function()
    local DUI, AB, _, _, key, asking = mage()
    T.isnil(key(), "keybinds are off")
    DUI:Set("ActionBars", "cdmKeybinds", true); pass(AB)
    T.eq(key(), "Q")
    T.falsy(asking())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm game: a profile from before keeps its procs without a key until its player says yes", function()
    local DUI, AB, D, id, key, asking = mage()
    local p = { modules = { ActionBars = { barsUpgrade = 5, cdmKeybinds = true } } }
    AB.UpgradeBars(p)
    T.eq(p.modules.ActionBars.cdmProcKeys, false, "pinned"); T.eq(p.modules.ActionBars.cdmProcOffer, true, "marked")
    p = { modules = {} }
    AB.UpgradeBars(p)
    T.isnil(p.modules.ActionBars.cdmProcKeys, "a new profile isn't")

    local function old()
        DUI:Set("ActionBars", "cdmProcKeys", false); DUI:Set("ActionBars", "cdmProcOffer", true)
    end
    old(); pass(AB)
    T.falsy(asking(), "keybinds off: nothing to ask")
    -- In a fight it waits.
    stub.combat = true
    DUI:Set("ActionBars", "cdmKeybinds", true); pass(AB)
    T.falsy(asking(), "never in a fight")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers(); pass(AB)
    T.truthy(asking(), "asked once it's over")
    T.isnil(key(), "no key while it's asked")
    T.falsy(AB.CdmCard.Fallback("keyShown", D.Current(), id), "the card says so too")
    -- No: nothing changes, and it isn't asked again.
    DUI.Widgets.Answer(false); stub.RunTimers(); pass(AB)
    T.isnil(key()); T.falsy(asking()); T.eq(DUI:Get("ActionBars", "cdmProcOffer"), false)
    -- Its own card still can.
    D.SetLook(D.Current(), id, "keyShown", true); pass(AB)
    T.eq(key(), "Q", "switched on for this icon")
    D.SetLook(D.Current(), id, "keyShown", false); pass(AB)
    T.isnil(key())
    D.Current().pieces[id].look = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm game: yes to the question puts keys on the procs", function()
    local DUI, AB, _, _, key, asking = mage()
    DUI:Set("ActionBars", "cdmProcKeys", false); DUI:Set("ActionBars", "cdmProcOffer", true)
    DUI:Set("ActionBars", "cdmKeybinds", true); pass(AB); stub.RunTimers()
    T.truthy(asking())
    DUI.Widgets.Answer(true); stub.RunTimers(); pass(AB)
    T.eq(key(), "Q"); T.falsy(asking())
    T.eq(DUI:Get("ActionBars", "cdmProcOffer"), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm game: a buff with no game icon goes by the game's spell alert where there is one", function()
    local DUI, AB, D, R, Fx = classWorld("MAGE", HOTSTREAK, { HOTSTREAK, PYRO })
    local id = CW.ID(HOTSTREAK, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, "icon", 0, 0)
    set.pieces[id].upGlow = true
    -- The game's buff row is hidden in its Edit Mode, so it has no icon to ask.
    CW.Setting("BuffIconCooldownViewer", "VisibleSetting", Enum.CooldownViewerVisibleSetting.Hidden)
    pass(AB)
    local h = AB.CdmAuras.Frame(id)
    T.truthy(h and h.selfWord, "drawn by Daylight UI, by " .. tostring(R.DrawnBy(id)))
    stub.EnterCombat()
    T.falsy(Fx.GlowShown(h))
    local sid = next(h.ids)
    stub.FireEvent("SPELL_ACTIVATION_OVERLAY_SHOW", sid); stub.RunTimers()
    T.truthy(Fx.GlowShown(h), "landed")
    stub.FireEvent("SPELL_ACTIVATION_OVERLAY_HIDE", sid); stub.RunTimers()
    T.falsy(Fx.GlowShown(h), "gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- When ready and On cooldown both on Hide leave the buff as the only thing that
-- shows the piece. Hidden, it has given up its spot, and it stayed gone for good
-- when the shield came up: only taking the piece off and adding it again helped.
local PW_SHIELD = 17
for _, shape in ipairs({ "icon", "bar" }) do
for _, row in ipairs({ ESSENTIAL, BUFFS }) do
for _, fight in ipairs({ false, true }) do
T.test(string.format("cdm game: hidden while ready and on cooldown, it still shows while the buff is up (%s, row %d, fight %s)",
    shape, row, tostring(fight)), function()
    local shield = row == BUFFS and 10901 or PW_SHIELD
    local DUI, AB, D, R = classWorld("PRIEST", PW_SHIELD, { PW_SHIELD })
    local id = CW.ID(shield, row)
    local set = D.Current()
    D.AddPiece(set, id, shape, 0, 0)
    local p = set.pieces[id]
    p.track, p.onReady, p.onCd = "both", "hide", "hide"
    pass(AB)
    local function item()
        if R.DrawnBy(id) == "game" then return CW.Item(id) end
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmOwn.Frame(id)
    end
    T.eq(item():GetAlpha(), 0, "ready: hidden")
    if fight then stub.EnterCombat(); stub.RunTimers() end
    for turn = 1, 2 do
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. turn, PW_SHIELD)
        CW.Cooldown(PW_SHIELD, 4)
        CW.Aura("player", PW_SHIELD, { duration = 30 }); stub.RunTimers()
        T.eq(item():GetAlpha(), 1, "the shield is up: shown")
        stub.Advance(4); CW.Cooldown(PW_SHIELD, nil); stub.RunTimers()
        T.eq(item():GetAlpha(), 1, "ready again, the shield still up: shown")
        CW.Unaura("player", PW_SHIELD); stub.RunTimers()
        T.eq(item():GetAlpha(), 0, "the shield is gone: hidden")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end
end

-- The client moves a bar's fill one whole unit of the bar's own scale at a time, and its
-- hard edge lands on whole pixels, so a long time ticked down (a player's videos). Seen
-- in game: only a bar at an eighth of the scale with a soft end glides. Everything on
-- the bar has to stay its normal size, and with Smooth bars off it's all undone.
local function fineBar(DUI, bar, on, what, texts)
    local fill = bar:GetStatusBarTexture()
    T.eq(bar:GetScale(), on and 1 / 8 or 1, what .. ": the bar's own scale")
    T.eq(fill:GetNumMaskTextures(), on and 1 or 0, what .. ": the soft end")
    if on then
        local m = fill:GetMaskTexture(1)
        T.eq(m.__texture, DUI.MEDIA .. "mask-soft-end.png", what)
        T.near(m:GetWidth() / 8, 8 * DUI.Pixel.Px(bar:GetParent(), 1), 0.001, what .. ": one pixel of it is soft")
    end
    for name, part in pairs(texts) do
        T.near(part:GetEffectiveScale(), bar:GetParent():GetEffectiveScale(), 0.0001, what .. ": normal size: " .. name)
    end
end

T.test("cdm bars: Smooth bars glides: fine steps and a soft end, aura and cooldown bars", function()
    local DUI, AB, D = classWorld("PALADIN", 20154, { 20154, 853 })
    DUI.DB.General().motion = true
    local set = D.Current()
    D.AddPiece(set, "s20154", "bar", 0, 0); D.SetTrack(set, "s20154", "aura")
    D.AddPiece(set, "s853", "bar", 0, -96); D.SetTrack(set, "s853", "cooldown")
    pass(AB)
    local h, f = AB.CdmBars.AuraFrame("s20154"), AB.CdmBars.CooldownFrame("s853")
    local btn = h.containers[1].c.__groups.a.button
    local parts = h.parts[btn]
    local _, _, _, x = parts.bar:GetPoint(1)
    local function both(on, what)
        fineBar(DUI, parts.bar, on, "aura bar, " .. what, { time = parts.time, name = parts.name })
        fineBar(DUI, f.Bar, on, "cooldown bar, " .. what, { time = f.Timer, name = f.Bar.Name })
        local _, _, _, now = parts.bar:GetPoint(1)
        T.near(now * parts.bar:GetScale(), x / 8, 0.001, "the aura bar's spot, " .. what)
    end
    both(true, "on")
    pass(AB); pass(AB)
    both(true, "after more passes")
    DUI.DB.General().smoothBars = false
    DUI:NotifyStyleChanged(); stub.RunTimers(); pass(AB)
    both(false, "off")
    DUI.DB.General().smoothBars = true
    DUI:NotifyStyleChanged(); stub.RunTimers(); pass(AB)
    both(true, "on again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cdm bars: Smooth bars glides on the game's own buff bar, and gives it back whole", function()
    local DUI, AB, D, R = world({ bars = { 199613 } })
    DUI.DB.General().motion = true
    local id = CW.ID(WALL, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, "bar", 0, 0)
    set.pieces[id].track = "buff"
    pass(AB)
    CW.Aura("player", WALL); stub.RunTimers(); pass(AB)
    local item = CW.Item(id)
    T.eq(R.DrawnBy(id), "game", "the game's bar")
    local texts = { name = item.Bar.Name, time = item.Bar.Duration }
    fineBar(DUI, item.Bar, true, "in the layout", texts)
    local clock = AB.BuffBars.Clock(id)
    if clock and clock.item then
        T.near(clock:GetEffectiveScale(), item:GetEffectiveScale(), 0.0001, "Daylight UI's time on it")
    end
    local _, _, _, x = item.Bar:GetPoint(1)
    D.RemovePiece(set, id)
    pass(AB)
    fineBar(DUI, item.Bar, false, "let go", texts)
    local _, _, _, now = item.Bar:GetPoint(1)
    T.near(now, x / 8, 0.001, "still in the same spot")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A bar animation picks its art by the bar's height, which an eighth of the scale
-- would make eight times too tall.
T.test("cdm bars: a gliding bar's animation still sees its real height", function()
    local DUI, AB, D = classWorld("PALADIN", 853, { 853 })
    DUI.DB.General().motion = true
    AB.db.cdmBarFx = { style = "comet" }
    local set = D.Current()
    D.AddPiece(set, "s853", "bar", 0, 0); D.SetTrack(set, "s853", "cooldown")
    pass(AB)
    local f = AB.CdmBars.CooldownFrame("s853")
    f.Bar:SetSize(200 * 8, 10 * 8)
    DUI.BarFx.Refresh()
    local thin
    for _, t in ipairs({ f.Bar:GetRegions() }) do
        if type(t.__texture) == "string" and t.__texture:find("barfx-comet", 1, true) then thin = t.__texture end
    end
    T.truthy(thin and thin:find("-thin", 1, true), "a 10 high bar wears the thin art: " .. tostring(thin))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
