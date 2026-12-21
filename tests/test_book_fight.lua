local stub = require("stub")
local BW = require("bookworld")

-- The spellbook in a fight (Book/Fight.lua, setting fightBook on). Daylight UI's
-- book stays, with a secure layer laid over it as the fight starts that casts,
-- scrolls, switches tabs and closes, and P, N and Escape go to it. The window
-- itself never turns protected, since it must open and close in a fight.

local function load(spec, settings)
    spec = spec or {}
    stub.Load({ before = function()
        BW.world(spec)()
        local book = { enabled = true }
        for k, v in pairs(settings or {}) do book[k] = v end
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = book } } } }
    end })
    return stub.book
end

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
local function settle() frame(30) end

local function open(ns) return DaylightUI.Win.IsOpen(ns.Window.frame) end
local function layer(ns) return ns.Fight.h end
local function aside() return DaylightUI.Win.Followers.aside end

-- A long book: one line of 40 spells, more than the list shows.
local function longBook()
    local items = {}
    for i = 1, 40 do items[i] = { name = "Spell " .. i, sub = "Rank 1", spellID = 1000 + i, icon = i } end
    items[#items + 1] = { name = "Toughness", sub = "Passive", spellID = 2000, icon = 99, passive = true }
    return { lines = { { name = "General", icon = 1, items = items } } }
end

local function casts(ns)
    local out = {}
    local n = layer(ns).list:GetAttribute("n") or 0
    for i = 1, n do out[i] = ns.Fight.casts[i] end
    return out
end

T.test("book fight: P in a fight opens ours on the spellbook, no error, the game's stays parked", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    T.eq(PlayerSpellsFrame:GetParent(), aside(), "not handed back")
    T.noerror(function() BW.Key("P"); settle() end)
    T.eq(open(ns), true)
    T.eq(ns.Window.frame.current, "spells")
    T.eq(PlayerSpellsFrame:IsShown(), false, "the game's book stays shut")
    local h = layer(ns)
    T.eq(h:GetAttribute("open"), true)
    T.eq(h.close:IsShown(), true, "our X is covered")
    T.eq(h.list:IsShown(), true, "the list casts")
    T.eq(stub.overrides.ESCAPE and stub.overrides.ESCAPE.click, "DaylightUIBookFightClose", "Escape closes it")
    T.eq(stub.ProtectedTree(ns.Window.frame), false, "our window never turns protected")
    T.noerror(function() BW.Key("P"); settle() end)
    T.eq(open(ns), false, "P again closes it")
    T.eq(h.list:IsShown(), false)
    T.eq(h.close:IsShown(), false)
    T.isnil(stub.overrides.ESCAPE, "Escape is the game's again")
    stub.LeaveCombat()
end)

T.test("book fight: a spell's cast button casts it; a passive gets none", function()
    local ns = load({ loaded = true, book = longBook() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local list = casts(ns)
    T.eq(#list, 40, "every spell, not the passive")
    local b = list[1]
    T.eq(b:GetAttribute("type1"), "spell")
    T.eq(b:GetAttribute("spell"), b.row.cell.spellID)
    T.eq(b:GetObjectType(), "Button")
    T.truthy(b:IsProtected())
    stub.LeaveCombat()
end)

T.test("book fight: the wheel scrolls the cast buttons and the list together", function()
    local ns = load({ loaded = true, book = longBook() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local h = layer(ns)
    local stack = ns.Window.frame.pages.spells.stack
    T.truthy((h.list:GetAttribute("max") or 0) > 0, "more than fits")
    local first = casts(ns)[1]
    T.eq(first:IsShown(), true, "the top spell shows")
    local wheel = h.list:GetScript("OnMouseWheel")
    T.noerror(function() for _ = 1, 3 do wheel(h.list, -1) end end)
    local at = h.list:GetAttribute("at")
    T.truthy(at > 0)
    T.near(stack:Scrolled(), at, 1e-6, "the rows went to the same spot")
    T.eq(first:IsShown(), false, "scrolled out of view: no button")
    -- A button keeps lying over its row: its top is the row's minus the scroll.
    local view = h.list:GetAttribute("view")
    for _, b in ipairs(casts(ns)) do
        local top = b:GetAttribute("y") - at
        if top >= 0 and top + b:GetAttribute("h") <= view then
            local _, _, _, x, y = b:GetPoint(1)
            T.near(-y, top, 1e-6)
            T.eq(x, b:GetAttribute("x"))
        end
    end
    for _ = 1, 50 do wheel(h.list, -1) end
    T.near(h.list:GetAttribute("at"), h.list:GetAttribute("max"), 1e-6, "stops at the end")
    T.eq(stack.bar.locked, true, "the pill doesn't drag it away")
    stub.LeaveCombat()
    T.isnil(stack.bar.locked)
end)

T.test("book fight: N opens talents, our tab back to the spellbook casts again", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    BW.Key("N")
    settle()
    local f, h = ns.Window.frame, layer(ns)
    T.eq(f.current, "talents")
    T.eq(h.list:IsShown(), false, "nothing casts over talents")
    T.noerror(function() h.tabs[1]:Click() end)
    settle()
    T.eq(f.current, "spells")
    T.eq(h:GetAttribute("page"), "spells")
    T.eq(h.list:IsShown(), true)
    -- The X's cover moved with the page's width (720 to 600, keeping the top middle).
    local _, _, _, xs = h.close:GetPoint(1)
    T.near(xs, h.close:GetAttribute("x-spells"), 1e-6)
    T.truthy(h.close:GetAttribute("x-talents") > h.close:GetAttribute("x-spells"))
    stub.LeaveCombat()
end)

T.test("book fight: Escape and our X close it through the layer", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    T.noerror(function() BW.Escape(); settle() end)
    T.eq(open(ns), false)
    T.eq(layer(ns).list:IsShown(), false)
    BW.Key("P")
    settle()
    T.noerror(function() layer(ns).close:Click(); settle() end)
    T.eq(open(ns), false, "the X's cover runs our X")
    T.eq(layer(ns):GetAttribute("open"), false)
    stub.LeaveCombat()
end)

T.test("book fight: open as the fight starts, it's covered at once and the game's hiding changes nothing", function()
    local ns = load()
    BW.Open(BW.SPELLBOOK)
    settle()
    stub.EnterCombat()
    local h = layer(ns)
    T.eq(h:GetAttribute("open"), true)
    T.eq(h.list:IsShown(), true)
    BW.Toggle(BW.SPELLBOOK)   -- the game's own toggle (the micro menu) hides its frame
    settle()
    T.eq(PlayerSpellsFrame:IsShown(), false)
    T.eq(open(ns), true, "ours stays: only the layer closes it")
    BW.Key("P")
    settle()
    T.eq(open(ns), false)
    stub.LeaveCombat()
end)

-- Seen in game: every ability used in a fight gave "SetCooldown ... Secret values
-- are only allowed during untainted execution" from the game's own spellbook.
for _, how in ipairs({ "its X", "its key", "Escape" }) do
    T.test("book fight: closed in a fight by " .. how .. ", the game's book opens clean from the menu afterwards", function()
        local ns = load()
        BW.MenuClick()
        settle()
        T.truthy(open(ns) and PlayerSpellsFrame:IsShown(), "both open before the fight")
        stub.EnterCombat()
        settle()
        T.isnil(BW.CastInFight(), "opened by the game: no error")
        T.noerror(function()
            if how == "its X" then layer(ns).close:Click() elseif how == "its key" then BW.Key("P") else BW.Escape() end
            settle()
        end)
        T.eq(open(ns), false)
        T.eq(PlayerSpellsFrame:IsShown(), false, "the game's went with it, in the fight")
        stub.LeaveCombat()
        settle()
        BW.MenuClick()
        settle()
        T.truthy(open(ns), "opens again")
        stub.EnterCombat()
        T.isnil(BW.CastInFight(), "a spell in the next fight")
        stub.LeaveCombat()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("book fight: closed by something else anyway, ours comes straight back", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    DaylightUI.Win.Shut(ns.Window.frame)
    settle()
    T.eq(open(ns), true, "never a layer over an empty spot")
    stub.LeaveCombat()
end)

T.test("book fight: search and folds rest in the fight, the list refills after it", function()
    local ns = load({ loaded = true, book = longBook() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local S, page = ns.Spells, ns.Window.frame.pages.spells
    local n = #S.Rows(page)
    S.Search("spell 1")
    S.Fold(S.data.sections[1], true)
    T.eq(#S.Rows(page), n, "the rows under the cast buttons stay")
    T.near(page.search:GetAlpha(), S.REST, 1e-6, "dimmed")
    page.search:SetText("spell 1")
    stub.LeaveCombat()
    settle()
    T.near(page.search:GetAlpha(), 1, 1e-6)
    T.truthy(#S.Rows(page) < n, "the search applies after the fight")
end)

T.test("book fight: the window holds still: no drag, grip, scale or making room", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    T.eq(DaylightUI.Win.Held(ns.Window.frame), true)
    stub.LeaveCombat()
    T.eq(DaylightUI.Win.Held(ns.Window.frame), false)
end)

-- Opening the game's book from Daylight UI's code would run it tainted: its spell
-- slots are filled under that taint, and in the next fight every cooldown update
-- errors (SetCooldown refuses the secret cooldown). So after the fight the game's
-- keys stay Daylight UI's until its window closes, and the game's book stays shut.
T.test("book fight: after the fight, ours opened in it keeps the keys, the game's book stays shut", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    BW.Key("N")
    settle()
    T.eq(PlayerSpellsFrame:IsShown(), false)
    stub.LeaveCombat()
    frame(2)
    T.eq(#BW.Calls("TaintedOpen"), 0, "never opened from Daylight UI's code")
    T.eq(PlayerSpellsFrame:IsShown(), false)
    T.eq(layer(ns).close:IsShown(), false)
    T.eq(open(ns), true)
    BW.Key("P")
    settle()
    T.eq(open(ns), true)
    T.eq(ns.Window.frame.current, "spells", "P turns to the spellbook")
    BW.Key("P")
    settle()
    T.eq(open(ns), false, "P again closes it")
    T.isnil(stub.overrides.P, "P is the game's again")
    T.isnil(stub.overrides.N)
    T.isnil(stub.overrides.ESCAPE)
    BW.Key("N")
    settle()
    T.eq(PlayerSpellsFrame:IsShown(), true, "the game's own key opens it again")
    T.eq(ns.Window.frame.current, "talents")
end)

T.test("book fight: Escape after the fight closes the window opened in it", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    stub.LeaveCombat()
    frame(2)
    BW.Escape()
    settle()
    T.eq(open(ns), false, "Escape closes it")
    T.isnil(stub.overrides.ESCAPE, "Escape is the game's again")
    T.eq(#BW.Calls("TaintedOpen"), 0)
end)

T.test("book fight: switched off, a fight hands the game's book back as before", function()
    local ns = load({ loaded = true }, { fightBook = false })
    stub.EnterCombat()
    T.eq(PlayerSpellsFrame:GetParent(), UIParent)
    T.isnil(stub.overrides.P)
    BW.Key("P")
    settle()
    T.eq(open(ns), false)
    T.eq(PlayerSpellsFrame:IsShown(), true)
    stub.LeaveCombat()
end)

T.test("book fight: after a fight P is the game's key again", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    stub.LeaveCombat()
    BW.Key("P")
    settle()
    T.eq(open(ns), true, "P is the game's key again: ours on its frame")
    T.eq(PlayerSpellsFrame:IsShown(), true)
end)

T.test("book fight: a fight starting with the list already right reads nothing again", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    stub.LeaveCombat()
    local reads = 0
    local read = ns.SpellData.Read
    ns.SpellData.Read = function(...) reads = reads + 1; return read(...) end
    stub.EnterCombat()
    T.eq(reads, 0)
    stub.LeaveCombat()
    DaylightUI:Set("Book", "hideLowRanks", false)
    stub.RunTimers()
    stub.EnterCombat()
    T.eq(reads, 1, "a setting changed while it was shut: read again (once, ahead of the pull)")
    stub.LeaveCombat()
    ns.SpellData.Read = read
end)

-- Counts the work a pull does on its first frame: spell list reads, cast
-- buttons given new attributes, and secure layouts of the list.
local function pullWork(ns)
    local W = DaylightUI.Win
    local reads, sets, lays = 0, 0, 0
    local read, set, exec = ns.SpellData.Read, W.SetCast, _G.SecureHandlerExecute
    ns.SpellData.Read = function(...) reads = reads + 1; return read(...) end
    W.SetCast = function(...) sets = sets + 1; return set(...) end
    _G.SecureHandlerExecute = function(f, ...)
        if f == ns.Fight.h.list then lays = lays + 1 end
        return exec(f, ...)
    end
    stub.EnterCombat()
    ns.SpellData.Read, W.SetCast, _G.SecureHandlerExecute = read, set, exec
    return reads, sets, lays
end

T.test("book fight: a pull on an unchanged list rewrites no cast button", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    T.truthy(#casts(ns) > 0, "the list has cast buttons")
    stub.LeaveCombat()
    stub.RunTimers()
    local reads, sets, lays = pullWork(ns)
    T.eq(reads, 0, "nothing read again")
    T.eq(sets, 0, "no cast button given its attributes again")
    T.eq(lays, 0, "the list isn't laid out again")
    stub.LeaveCombat()
end)

T.test("book fight: spells changing while the book is shut are laid out before the pull", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    stub.LeaveCombat()
    stub.RunTimers()
    local items = BW.book.lines[2].items
    items[#items + 1] = { name = "Overpower", sub = "Rank 1", spellID = 7384, icon = 23 }
    stub.FireEvent("LEARNED_SPELL_IN_SKILL_LINE")
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()   -- a moment later, still out of combat
    local reads, sets = pullWork(ns)
    T.eq(reads, 0, "the list was read ahead, not on the fight's first frame")
    T.eq(sets, 0, "the cast buttons were set ahead too")
    local found
    for _, b in ipairs(casts(ns)) do
        if b:GetAttribute("spell") == 7384 then found = b end
    end
    T.truthy(found, "the new spell has its cast button in the fight")
    T.eq(found:GetAttribute("type1"), "spell")
    stub.LeaveCombat()
end)

T.test("book fight: a spell change in a fight, book shut, is laid out once it ends", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    stub.FireEvent("SPELLS_CHANGED")
    stub.LeaveCombat()
    stub.RunTimers()
    local reads = pullWork(ns)
    T.eq(reads, 0, "read after the last fight, not at the next pull")
    stub.LeaveCombat()
end)

T.test("book fight: a /reload in a fight builds the layer after it; that fight keeps the game's book", function()
    local ns
    stub.Load({ before = function()
        BW.world({ loaded = true })()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
        stub.combat = true
    end })
    ns = stub.book
    T.isnil(ns.Fight.h, "nothing secure made in the fight")
    stub.LeaveCombat()
    T.truthy(ns.Fight.h, "made once it's over")
    stub.EnterCombat()
    BW.Key("P")
    settle()
    T.eq(open(ns), true, "the next fight has ours")
    stub.LeaveCombat()
end)

-- The section chips in a fight: each has a secure button over it that scrolls the
-- cast buttons to its section, as the wheel does.

-- Sections named and filled as asked ({ name, spells }, ...).
local function sections(list)
    local lines, id = {}, 1000
    for i, want in ipairs(list) do
        local items = {}
        for k = 1, want[2] do
            id = id + 1
            items[k] = { name = want[1] .. " " .. k, sub = "Rank 1", spellID = id, icon = k }
        end
        lines[i] = { name = want[1], icon = i, items = items }
    end
    return { lines = lines }
end
local function schools()
    return sections({ { "General", 40 }, { "Arms", 30 }, { "Fury", 30 }, { "Protection", 2 } })
end

local function chipCover(ns, i) return layer(ns).chips.covers[i] end
local function offset(ns, i) return ns.Spells.sectionAt[ns.Spells.data.sections[i]] end

-- The rows, the cast buttons and the secure offset all stand at `at`.
local function standsAt(ns, at, msg)
    local list = layer(ns).list
    local stack = ns.Window.frame.pages.spells.stack
    T.near(list:GetAttribute("at"), at, 1e-6, msg .. ": the secure offset")
    T.near(stack:Scrolled(), at, 1e-6, msg .. ": the rows")
    local view, shown = list:GetAttribute("view"), 0
    for _, b in ipairs(casts(ns)) do
        local y, h = b:GetAttribute("y") - at, b:GetAttribute("h")
        local top, bottom = math.max(y, 0), math.min(y + h, view)
        T.eq(b:IsShown(), bottom - top >= 1, msg .. ": only rows in view cast")
        if b:IsShown() then
            shown = shown + 1
            T.near(-select(5, b:GetPoint(1)), top, 1e-6, msg .. ": a button lies over its row")
        end
    end
    T.truthy(shown > 0, msg .. ": something casts")
end

T.test("book fight: a section chip jumps the list and its cast buttons together, the wheel goes on from there", function()
    local ns = load({ loaded = true, book = schools() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local h = layer(ns)
    local page = ns.Window.frame.pages.spells
    for i = 1, 4 do
        T.eq(page.chips[i]:IsShown(), true)
        T.eq(chipCover(ns, i):IsVisible(), true, "chip " .. i .. " is covered")
        T.near(page.chips[i]:GetAlpha(), 1, 1e-6, "and not dimmed")
    end
    T.truthy(offset(ns, 2) > 0 and offset(ns, 3) < h.list:GetAttribute("max"), "a long list")
    T.noerror(function() chipCover(ns, 3):Click() end)
    standsAt(ns, offset(ns, 3), "Fury")
    T.eq(ns.Spells.jumped, ns.Spells.data.sections[3], "Fury is the one jumped to")
    local wheel = h.list:GetScript("OnMouseWheel")
    T.noerror(function() wheel(h.list, 1) end)
    standsAt(ns, offset(ns, 3) - h.list:GetAttribute("step"), "a wheel turn up")
    T.noerror(function() chipCover(ns, 2):Click() end)
    standsAt(ns, offset(ns, 2), "Arms")
    T.eq(ns.Spells.jumped, ns.Spells.data.sections[2])
    T.noerror(function() chipCover(ns, 1):Click() end)
    standsAt(ns, 0, "General")
    stub.LeaveCombat()
end)

T.test("book fight: the last section's chip stops at the list's end", function()
    local ns = load({ loaded = true, book = schools() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local max = layer(ns).list:GetAttribute("max")
    T.truthy(offset(ns, 4) > max, "its header can't reach the top")
    T.noerror(function() chipCover(ns, 4):Click() end)
    standsAt(ns, max, "Protection")
    local wheel = layer(ns).list:GetScript("OnMouseWheel")
    T.noerror(function() wheel(layer(ns).list, -1) end)
    standsAt(ns, max, "nothing below it")
    stub.LeaveCombat()
end)

T.test("book fight: a list that fits whole has chips that go nowhere", function()
    local ns = load({ loaded = true })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    T.eq(layer(ns).list:GetAttribute("max"), 0)
    T.noerror(function() chipCover(ns, 4):Click() end)
    standsAt(ns, 0, "still at the top")
    stub.LeaveCombat()
end)

T.test("book fight: a folded section's chip goes to its header, and unfolds it again after the fight", function()
    local ns = load({ book = schools() })
    BW.Open(BW.SPELLBOOK)
    settle()
    local S = ns.Spells
    S.Fold(S.data.sections[2], true)
    settle()
    stub.EnterCombat()
    local n = #casts(ns)
    T.noerror(function() chipCover(ns, 2):Click() end)
    standsAt(ns, offset(ns, 2), "the folded header")
    T.eq(S.IsFolded(S.data.sections[2]), true, "it stays folded")
    T.eq(#casts(ns), n)
    stub.LeaveCombat()
    settle()
    T.eq(chipCover(ns, 2):IsVisible(), false, "the cover is gone")
    local page = ns.Window.frame.pages.spells
    T.noerror(function() page.chips[2]:Click(); settle() end)
    T.eq(S.IsFolded(S.data.sections[2]), false, "the normal way unfolds")
    T.near(page.stack:Scrolled(), offset(ns, 2), 1e-6)
    T.noerror(function() page.chips[3]:Click(); settle() end)
    T.near(page.stack:Scrolled(), offset(ns, 3), 1e-6, "and jumps")
    -- The next fight knows the unfolded list.
    stub.EnterCombat()
    standsAt(ns, offset(ns, 3), "the next fight starts where the list is")
    T.noerror(function() chipCover(ns, 2):Click() end)
    standsAt(ns, offset(ns, 2), "the next fight")
    stub.LeaveCombat()
end)

T.test("book fight: sections inside More stay out of reach, the chips beside it work", function()
    local list = {}
    for i = 1, 8 do list[i] = { "A long school " .. i, 20 } end
    local ns = load({ loaded = true, book = sections(list) })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local S, page = ns.Spells, ns.Window.frame.pages.spells
    T.eq(page.more:IsShown(), true)
    T.truthy(#S.folded > 0)
    T.near(page.more:GetAlpha(), S.REST, 1e-6, "More is dimmed")
    local shown = 8 - #S.folded
    T.truthy(shown >= 2)
    for i = 1, 8 do
        local b = chipCover(ns, i)
        T.eq(b ~= nil and b:IsVisible(), i <= shown, "only chips on the row are covered")
    end
    T.noerror(function() chipCover(ns, 2):Click() end)
    standsAt(ns, offset(ns, 2), "a chip beside More")
    local was = S.jumped
    S.Jump(S.folded[1])   -- a pick from a menu left open as the fight began
    standsAt(ns, offset(ns, 2), "a pick in More")
    T.eq(S.jumped, was)
    stub.LeaveCombat()
    settle()
    T.near(page.more:GetAlpha(), 1, 1e-6)
end)

-- The talents page is wider than the spellbook, so more chips fit at its width.
T.test("book fight: chips are covered for the spellbook's own width when the book was last on talents", function()
    local ns = load({ book = sections({ { "Thirteen long", 20 }, { "Thirteen more", 20 }, { "Thirteen else", 20 },
        { "Thirteen last", 20 } }) })
    BW.Open(BW.SPELLBOOK)
    settle()
    local f = ns.Window.frame
    local page = f.pages.spells
    BW.Open(BW.TALENTS)
    settle()
    -- The page follows the window's edge, as its anchors make it do in game.
    page.GetWidth = function() return f:GetWidth() end
    page:GetScript("OnSizeChanged")(page, f:GetWidth(), f:GetHeight())
    T.falsy(page.more:IsShown(), "they all fit at the talents page's width")
    stub.EnterCombat()
    T.eq(f.current, "talents")
    T.eq(layer(ns).chips:IsShown(), false, "no chip cover over talents")
    BW.Key("P")
    settle()
    T.eq(f.current, "spells")
    local w = ns.Window.PageSize("spells")
    T.eq(page.more:IsShown(), true, "they don't all fit the spellbook")
    local n = 0
    for i, chip in ipairs(page.chips) do
        local b = chipCover(ns, i)
        T.eq(b ~= nil and b:IsVisible(), chip:IsShown(), "chip " .. i)
        if chip:IsShown() then
            n = n + 1
            local _, _, _, bx, by = b:GetPoint(1)
            local _, _, _, cx, cy = chip:GetPoint(1)
            T.near(bx + w / 2, cx, 1e-6, "right over it")
            T.near(by + DaylightUI.Win.HEADER + 1, cy, 1e-6)
            T.eq(b:GetWidth(), chip:GetWidth())
            T.eq(b:GetHeight(), chip:GetHeight())
        end
    end
    T.truthy(n >= 2)
    T.noerror(function() chipCover(ns, 2):Click() end)
    standsAt(ns, offset(ns, 2), "the second chip")
    stub.LeaveCombat()
end)

T.test("book fight: a jump survives a visit to talents, and the chips keep working after it", function()
    local ns = load({ loaded = true, book = schools() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local h = layer(ns)
    chipCover(ns, 2):Click()
    T.noerror(function() h.tabs[2]:Click(); settle() end)
    T.eq(ns.Window.frame.current, "talents")
    T.eq(chipCover(ns, 3):IsVisible(), false, "nothing invisible over talents")
    T.noerror(function() h.tabs[1]:Click(); settle() end)
    T.eq(chipCover(ns, 3):IsVisible(), true)
    standsAt(ns, offset(ns, 2), "back on the spellbook")
    T.noerror(function() chipCover(ns, 3):Click() end)
    standsAt(ns, offset(ns, 3), "Fury")
    BW.Key("P")
    settle()
    T.eq(open(ns), false)
    T.eq(chipCover(ns, 3):IsVisible(), false, "closed: nothing left on screen")
    stub.LeaveCombat()
end)

T.test("book fight: a covered chip still lights on hover and clicks with its sound", function()
    local ns = load({ loaded = true, book = schools() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local chip, b = ns.Window.frame.pages.spells.chips[2], chipCover(ns, 2)
    b:GetScript("OnEnter")(b)
    settle()
    T.near(chip.glow, 1, 1e-6, "lit")
    b:GetScript("OnLeave")(b)
    settle()
    T.near(chip.glow, 0, 1e-6)
    local played = {}
    local play = DaylightUI.Sound.Play
    DaylightUI.Sound.Play = function(name) played[#played + 1] = name end
    local ok, err = pcall(b.Click, b)
    DaylightUI.Sound.Play = play
    T.truthy(ok, tostring(err))
    T.deq(played, { "click" }, "one click")
    stub.LeaveCombat()
end)

T.test("book fight: the chips' covers are secure, off the window, and closed to addon code in the fight", function()
    local ns = load({ loaded = true, book = schools() })
    stub.EnterCombat()
    BW.Key("P")
    settle()
    local b = chipCover(ns, 2)
    T.truthy(b:IsProtected())
    T.eq(stub.ProtectedTree(ns.Window.frame), false, "the window stays free to open and close")
    T.errors(function() b:SetAttribute("to", 0) end, "refused in a fight")
    T.errors(function() layer(ns).list:SetAttribute("at", 0) end, "refused in a fight")
    -- Everything a click sets off in addon code stays clear of them.
    T.noerror(function() b:Click(); ns.Spells.Soon(); ns.Spells.Fill(); settle() end)
    standsAt(ns, offset(ns, 2), "Arms")
    stub.LeaveCombat()
end)
