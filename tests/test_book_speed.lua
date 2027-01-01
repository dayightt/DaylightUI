local stub = require("stub")
local BW = require("bookworld")
local SW = require("spellworld")
local TW = require("talentworld")

-- Work the spellbook skips when what it shows is still right: a form, a stance or
-- the pet's bar says the spells changed while the book is mostly the same.

local FORM = "UPDATE_SHAPESHIFT_FORM"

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

local function load(world, game)
    stub.Load({ game = game, before = function()
        world()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end })
    return stub.book
end

-- The book opened once and shut again, then a pull, so all of it is laid out.
local function shut(ns)
    BW.Open(BW.SPELLBOOK)
    frame(30)
    BW.Escape()
    frame(30)
    stub.EnterCombat()
    stub.LeaveCombat()
    frame(2)
    return ns.Window.frame.pages.spells
end

local function forever(spec)
    spec = spec or {}
    spec.loaded = true
    local ns = load(BW.world(spec))
    return ns, shut(ns)
end

local function retail(spec)
    local ns = load(SW.world(spec), "retail")
    return ns, shut(ns)
end

local function cellOf(page, name)
    for _, p in ipairs(page.stack.used) do
        for _, b in ipairs(p.cells or {}) do
            if b:IsShown() and b.cell and b.cell.name == name then return b end
        end
    end
end

-- Counts calls of t[name] while work() runs.
local function count(t, name, work)
    local n, real = 0, t[name]
    t[name] = function(...) n = n + 1; return real(...) end
    local ok, err = pcall(work)
    t[name] = real
    if not ok then error(err, 0) end
    return n
end

local function castOf(ns, name)
    for _, b in ipairs(ns.Fight.casts) do
        if b.row and b.row.cell and b.row.cell.name == name then return b end
    end
end

T.test("book speed: a form or pet bar change with the same spells redraws nothing in a shut book", function()
    for _, make in ipairs({ forever, retail }) do
        local ns = make()
        for _, event in ipairs({ FORM, "PET_BAR_UPDATE", "SPELLS_CHANGED" }) do
            local cells = 0
            local renders = count(ns.Spells, "Render", function()
                cells = count(ns.Spells, "PaintCell", function() stub.FireEvent(event); stub.RunTimers() end)
            end)
            T.eq(renders .. " / " .. cells, "0 / 0", event)
            T.isnil(ns.Spells.dirty, "and the next opening has nothing to do either")
        end
        -- The next pull still casts from every row.
        T.eq(count(ns.Spells, "Render", stub.EnterCombat), 0)
        T.truthy(castOf(ns, make == retail and "Frost Strike" or "Rend"))
        stub.LeaveCombat()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)

T.test("book speed: shifting around lays the list out once, a moment after the last change", function()
    local ns = forever()
    local item = BW.book.lines[1].items[1]
    local renders = count(ns.Spells, "Render", function()
        for i = 1, 3 do
            item.icon = 100 + i
            stub.FireEvent(FORM)
            stub.FireEvent(FORM)
            stub.RunTimersOnce()
        end
        stub.RunTimers()
    end)
    T.eq(renders, 1)
    T.eq(cellOf(ns.Window.frame.pages.spells, "Attack").icon:GetTexture(), 103, "as it is after the last one")
end)

T.test("book speed: what a form really changes is drawn and cast at the next pull", function()
    local ns, page = forever()
    local items = BW.book.lines[2].items
    items[1].icon, items[1].sub, items[1].spellID = 99, "Rank 3", 285   -- Heroic Strike
    stub.FireEvent(FORM)
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    local row = cellOf(page, "Heroic Strike")
    T.eq(row.icon:GetTexture(), 99)
    T.eq(row.rank:GetText(), "Rank 3")
    stub.EnterCombat()
    T.eq(castOf(ns, "Heroic Strike"):GetAttribute("spell"), 285)
    stub.LeaveCombat()
    -- A pull before the wait is over is right too.
    table.remove(items, 1)
    stub.FireEvent("SPELLS_CHANGED")
    stub.EnterCombat()
    T.isnil(castOf(ns, "Heroic Strike"), "gone from the book, gone from the fight")
    T.eq(castOf(ns, "Rend"):GetAttribute("spell"), 772)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("book speed: a pet's spell set to autocast while the book is shut shows its light", function()
    local book = BW.MageBook()
    book.pet = { { name = "Firebolt", sub = "Rank 1", spellID = 3110, icon = 5, autocast = true } }
    local ns, page = forever({ book = book })
    T.falsy(cellOf(page, "Firebolt").cell.autoOn)
    BW.book.pet[1].autoOn = true
    stub.FireEvent("PET_BAR_UPDATE")
    stub.RunTimers()
    T.eq(cellOf(page, "Firebolt").cell.autoOn, true)
    BW.book.pet = nil
    stub.FireEvent("PET_BAR_UPDATE")
    stub.RunTimers()
    T.isnil(cellOf(page, "Firebolt"), "the pet went")
    stub.EnterCombat()
    T.isnil(castOf(ns, "Firebolt"))
    stub.LeaveCombat()
end)

T.test("book speed: an unlearned spell's level line follows your level", function()
    local book = BW.WarriorBook()
    table.insert(book.lines[2].items, { name = "Mortal Strike", sub = "Rank 1", spellID = 12294, icon = 24, future = true, level = 40 })
    local ns, page = forever({ book = book })
    local level = 39
    _G.UnitLevel = function() return level end
    ns.Spells.Fill(page)
    local before = cellOf(page, "Mortal Strike").rank:GetText()
    level = 40
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    T.truthy(cellOf(page, "Mortal Strike").rank:GetText() ~= before, "no longer waits for level 40")
end)

T.test("book speed: a changed setting still lays a shut book out again", function()
    local ns = forever()
    local renders = count(ns.Spells, "Render", function()
        stub.FireEvent(FORM)
        DaylightUI:Set("Book", "hidePassives", true)
        stub.FireEvent(FORM)
        stub.RunTimers()
    end)
    T.eq(renders, 1)
    T.isnil(cellOf(ns.Window.frame.pages.spells, "Hardiness"))
end)

T.test("book speed: a spell put on a bar while the book was shut has no shimmer when it opens in a fight", function()
    local ns, page = forever()
    T.truthy(cellOf(page, "Rend").offBars)
    stub.slots[5] = { spellID = 772 }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 5)
    stub.FireEvent(FORM)
    stub.RunTimers()
    stub.EnterCombat()
    BW.Key("P")
    frame(10)
    T.falsy(cellOf(page, "Rend").offBars)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.slots[5] = nil
    stub.LeaveCombat()
end)

T.test("book speed: retail's groups, glyphs, locks and assistant follow while the book is shut", function()
    local late = SW.GROUPS[SW.PATH].spells[3]
    local ns, page = retail()
    -- A dungeon finished: one more spell in the group.
    late.known = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    stub.EnterCombat()
    local tray = ns.Fight.trays[1]
    T.eq(tray.casts[3] and tray.casts[3]:GetAttribute("spell"), late.spellID, "its tray casts it in the fight")
    stub.LeaveCombat()
    late.known = false
    -- A glyph and a party sync lock, which the book's own list doesn't tell.
    SW.glyphs[49143], SW.locked[49576] = true, true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    local strike, grip = cellOf(page, "Frost Strike"), cellOf(page, "Death Grip")
    T.truthy(strike.glyph and strike.glyph:IsShown())
    T.truthy(grip.lock and grip.lock:IsShown())
    -- The assistant uses other spells now, the book is the same.
    local cvar = _G.GetCVarBool
    _G.GetCVarBool = function(name) if name == ns.RetailSpells.HIGHLIGHT_CVAR then return true end return cvar and cvar(name) end
    ns.RetailSpells.PaintAllAssist()
    T.truthy(strike.assisted)
    T.falsy(grip.assisted)
    C_AssistedCombat.GetRotationSpells = function() return { 49576 } end
    local renders = count(ns.Spells, "Render", function() stub.FireEvent("SPELLS_CHANGED"); stub.RunTimers() end)
    _G.GetCVarBool = cvar
    T.eq(renders, 0)
    T.falsy(strike.assisted, "the mark left")
    T.truthy(grip.assisted, "and went to the new one")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("book speed: a pull reads the self-cast key once, not once a spell, and always the one set now", function()
    for _, make in ipairs({ forever, retail }) do
        local ns = make()
        local keys = stub.modifiedClicks
        local self, link, pick = keys.SELFCAST, keys.CHATLINK, keys.PICKUPACTION
        keys.SELFCAST, keys.CHATLINK, keys.PICKUPACTION = "ALT", "SHIFT", "SHIFT"
        T.eq(count(ns.Cast, "SelfPrefix", stub.EnterCombat), 1)
        local name = make == retail and "Frost Strike" or "Rend"
        T.eq(castOf(ns, name):GetAttribute("alt-unit1"), "player")
        stub.LeaveCombat()
        keys.SELFCAST = "CTRL"
        stub.EnterCombat()
        T.eq(castOf(ns, name):GetAttribute("ctrl-unit1"), "player")
        T.isnil(castOf(ns, name):GetAttribute("alt-unit1"))
        stub.LeaveCombat()
        -- On the link's key it never casts.
        keys.SELFCAST = "SHIFT"
        stub.EnterCombat()
        T.isnil(castOf(ns, name):GetAttribute("shift-unit1"))
        stub.LeaveCombat()
        keys.SELFCAST, keys.CHATLINK, keys.PICKUPACTION = self, link, pick
    end
end)

T.test("book speed: a burst of cooldown events paints the open book at once and once more", function()
    local ns = forever()
    BW.Open(BW.SPELLBOOK)
    frame(30)
    local b = cellOf(ns.Window.frame.pages.spells, "Rend")
    local now, shown = 0, nil
    b.cd.SetCooldownFromDurationObject = function() shown = now end
    b.cd.Clear = b.cd.SetCooldownFromDurationObject
    local first
    local paints = count(ns.Spells, "Cooldowns", function()
        for i = 1, 6 do
            now = i
            stub.FireEvent("SPELL_UPDATE_COOLDOWN")
            first = first or shown
        end
        stub.RunTimers()
    end)
    T.eq(first, 1, "no wait for the first")
    T.eq(paints, 2)
    T.eq(shown, 6, "the last one is what shows")
end)

T.test("book speed: someone else's spec change leaves your PvP talents alone", function()
    local ns = load(TW.world({}), "retail")
    BW.Open(BW.TALENTS)
    frame(30)
    local event = "PLAYER_SPECIALIZATION_CHANGED"
    T.eq(count(ns.PvpTalents, "Fill", function()
        for i = 1, 4 do stub.FireEvent(event, "party" .. i) end
    end), 0)
    T.truthy(count(ns.PvpTalents, "Fill", function() stub.FireEvent(event, "player") end) > 0, "yours is drawn")
end)
