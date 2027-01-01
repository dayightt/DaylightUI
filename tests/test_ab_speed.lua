local stub = require("stub")
local CW = require("cdmworld")
local ABW = require("abworld")

-- Work the action bars and the Cooldown Manager skip when nothing it reads has
-- changed: the reads, passes and timers a fight or an idle minute repeats. Each
-- test counts the waste its fix removes, and checks what the player sees still
-- follows the game.

local SHOUT, REND, BLOCK, RAGE, CLAP, WALL = 6673, 772, 2565, 2687, 6343, 871
local ESSENTIAL = 0

-- A warrior with the game's own Cooldown Manager (tests/cdmworld.lua), Rend held
-- by the game's icon and Thunder Clap drawn by Daylight UI's own.
local function cdm()
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        CW.Install({ with = SHOUT, known = { SHOUT, REND, BLOCK, RAGE, CLAP, WALL }, showAll = true })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local set = AB.CdmData.Current()
    AB.CdmData.AddPiece(set, CW.ID(REND, ESSENTIAL), "icon", 0, 0)
    AB.CdmData.AddPiece(set, CW.ID(CLAP, ESSENTIAL), "icon", 60, 0)
    AB.CdmData.Changed(); AB.CdmRows.Refresh(); stub.RunTimers()
    return DUI, AB
end

-- Counts C_Spell.GetSpellCooldown asked for the spells in ids. Returns the count
-- so far, and the undo.
local function countCooldownReads(ids)
    local n, real = 0, C_Spell.GetSpellCooldown
    C_Spell.GetSpellCooldown = function(id, ...)
        if ids[id] then n = n + 1 end
        return real(id, ...)
    end
    return function() return n end, function() C_Spell.GetSpellCooldown = real end
end

local function usableChange() stub.FireEvent("SPELL_UPDATE_USABLE"); stub.RunTimers() end

-- SPELL_UPDATE_USABLE comes with every rage, energy or mana change and the
-- target's health, in a fight and with every regen tick out of one. It used to
-- read every held spell's cooldown and charges again.
T.test("ab speed: a usable change reads no cooldown for a spell read as ready, and still dims it", function()
    local _, AB = cdm()
    local Fx = AB.CdmEffects
    local rend = CW.Item(CW.ID(REND, ESSENTIAL))
    T.eq(AB.CdmRows.DrawnBy(CW.ID(REND, ESSENTIAL)), "game")
    T.eq(AB.CdmRows.DrawnBy(CW.ID(CLAP, ESSENTIAL)), "own icon")
    local can = { [REND] = true, [CLAP] = true }
    local realUsable = C_Spell.IsSpellUsable
    C_Spell.IsSpellUsable = function(id) return can[id] == true, false end
    local reads, undo = countCooldownReads({ [REND] = true, [CLAP] = true })
    usableChange()
    T.eq(reads(), 0, "both ready: no cooldown read")
    T.eq(Fx.State(rend).usable, true)
    can[REND] = false
    usableChange()
    T.eq(reads(), 0, "still none")
    T.eq(Fx.State(rend).usable, false, "the usable answer is read every time")
    T.eq(Fx.State(rend).onCooldown, false, "the cooldown state kept")
    can[REND] = true
    usableChange()
    T.eq(Fx.State(rend).usable, true)
    -- A cooldown event still reads in full, and a spell on cooldown is read on
    -- a usable change too (its end, a wand shot's lockout).
    CW.Cooldown(REND, 10); stub.RunTimers()
    T.truthy(reads() >= 2, "the cooldown event read both")
    T.eq(Fx.State(rend).onCooldown, true)
    local before = reads()
    usableChange()
    T.eq(reads() - before, 1, "only Rend, on cooldown, is read again")
    CW.Cooldown(REND, nil); stub.RunTimers()
    T.eq(Fx.State(rend).onCooldown, false, "ready again")
    -- A pull can turn the reads secret, so the first usable change in a fight
    -- reads everything once more.
    stub.EnterCombat()
    before = reads()
    usableChange()
    T.eq(reads() - before, 2, "after the pull: both read")
    before = reads()
    usableChange()
    T.eq(reads() - before, 0, "then the ready ones rest again")
    stub.LeaveCombat()
    undo()
    C_Spell.IsSpellUsable = realUsable
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Every pass in a fight asked the game for the whole spell list again once it was
-- forgotten (a viewer shown at the pull forgets it).
T.test("ab speed: the spell list read in a fight is kept for it, unless a read came back secret", function()
    local _, AB = cdm()
    local R, Own = AB.CdmRows, AB.CdmOwn
    local reads, realRead = 0, Own.Read
    Own.Read = function(...) reads = reads + 1; return realRead(...) end
    stub.EnterCombat()
    Own.Forget()
    for _ = 1, 3 do R.Refresh(); stub.RunTimers() end
    T.eq(reads, 1, "three passes in a fight, one read")
    stub.LeaveCombat(); stub.RunTimers()
    R.Refresh(); stub.RunTimers()
    T.eq(reads, 2, "read fresh once the fight is over")
    -- One secret id in the answer: nothing kept, every pass reads again.
    local CV = _G.C_CooldownViewer
    local realSet = CV.GetCooldownViewerCategorySet
    CV.GetCooldownViewerCategorySet = function(...)
        local out = {}
        for i, v in ipairs(realSet(...) or {}) do out[i] = v end
        out[#out + 1] = stub.Secret(999999)
        return out
    end
    stub.EnterCombat()
    Own.Forget()
    reads = 0
    for _ = 1, 3 do R.Refresh(); stub.RunTimers() end
    T.eq(reads, 3, "a secret answer is never kept")
    CV.GetCooldownViewerCategorySet = realSet
    stub.LeaveCombat()
    Own.Read = realRead
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A pass runs on every aura change in a fight, mostly with the same pieces up.
T.test("ab speed: a pass with the same pieces up lays nothing out again; a change or a dragged chain does", function()
    local _, AB = cdm()
    local R, D = AB.CdmRows, AB.CdmData
    local lays, realLayout = 0, D.Layout
    D.Layout = function(...) lays = lays + 1; return realLayout(...) end
    R.Refresh(); stub.RunTimers()
    R.Refresh(); stub.RunTimers()
    T.eq(lays, 0, "two passes, the layout kept")
    local set = D.Current()
    local rend = CW.ID(REND, ESSENTIAL)
    D.Changed(); R.Refresh(); stub.RunTimers()
    T.eq(lays, 1, "the layout changed: laid out")
    -- The editor moves a chain's spot while dragging, before it calls the
    -- change in.
    set.pieces[rend].x = 200
    R.Refresh(); stub.RunTimers()
    T.eq(lays, 2, "a chain moved: laid out")
    T.eq(_G["DaylightUICdmPiece1_" .. rend].goalX, 200, "and the piece follows")
    D.Layout = realLayout
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The pet's health comes several times a second in a fight.
T.test("ab speed: the pet's events are looked at once a frame, a new pet kept among them", function()
    local _, AB = cdm()
    local A = AB.CdmAuras
    local calls, realPet = {}, A.PetChanged
    A.PetChanged = function(newPet) calls[#calls + 1] = newPet == true; return realPet(newPet) end
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.FireEvent("UNIT_FLAGS", "pet")
    stub.RunTimers()
    T.deq(calls, { false }, "three events, one look")
    calls = {}
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.FireEvent("UNIT_PET", "player")
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.RunTimers()
    T.deq(calls, { true }, "a new pet among them: told so")
    A.PetChanged = realPet
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The action bars --------------------------------------------------------

local function bars(opts)
    opts = opts or {}
    return stub.Load({ actionbars = true, before = function() ABW.newWorld(opts) end })
end
local function btn(key, i) return stub.actionbars.Bars.buttons[key][i] end
local function cooldowns() stub.FireEvent("SPELL_UPDATE_COOLDOWN"); stub.RunTimers() end

-- During the global cooldown every button asks whether its cooldown is a real
-- one, each paint.
T.test("ab speed: one paint asks each spell's cooldown once, and every button with it still pings", function()
    local DUI = bars({ slots = { [1] = { texture = "a", spellID = 11 }, [2] = { texture = "a", spellID = 11 } } })
    local bumps, bump = {}, DUI.Motion.Bump
    DUI.Motion.Bump = function(region, ...) bumps[region] = (bumps[region] or 0) + 1; return bump(region, ...) end
    stub.EnterCombat()
    stub.slots[1].cooldown, stub.slots[2].cooldown = true, true
    local reads, undo = countCooldownReads({ [11] = true })
    stub.spellCooldowns[11] = "gcd"
    cooldowns()
    T.eq(reads(), 1, "two buttons, one spell: one read")
    stub.spellCooldowns[11] = "real"
    cooldowns()
    T.eq(reads(), 2, "a new paint asks again")
    undo()
    local b1, b2 = btn("main", 1), btn("main", 2)
    b1.cooldown:GetScript("OnCooldownDone")(b1.cooldown)
    b2.cooldown:GetScript("OnCooldownDone")(b2.cooldown)
    T.eq(bumps[b1.icon], 1, "the first pings")
    T.eq(bumps[b2.icon], 1, "and the second, from the same answer")
    stub.LeaveCombat()
    DUI.Motion.Bump = bump
end)

-- With a slot that can't be read (secret), the key map came back partial and was
-- built again for every icon of every pass.
T.test("ab speed: a key map read with a slot hidden is kept until the bars, bindings or fight change", function()
    bars({ bindings = { ACTIONBUTTON1 = { "1" }, ACTIONBUTTON2 = { "2" } },
        slots = { [1] = { texture = "a", spellID = 11 }, [2] = { texture = "b", spellID = 12 } } })
    local Keys = stub.actionbars.Keys
    local realName = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) return ({ [11] = "Rend", [12] = "Hamstring" })[id] end
    stub.slots[1].spellID = stub.Secret(11)
    Keys.OnEvent("UPDATE_BINDINGS")
    local asked, real = 0, _G.GetActionInfo
    _G.GetActionInfo = function(...) asked = asked + 1; return real(...) end
    Keys.CastKey("Hamstring")
    local once = asked
    T.truthy(once > 0, "read")
    Keys.CastKey("Hamstring"); Keys.CastKey("Rend")
    T.eq(asked, once, "asked again: the same map")
    stub.slots[1].spellID = 11
    Keys.OnEvent("ACTIONBAR_SLOT_CHANGED")
    T.eq(Keys.CastKey("Hamstring"), "2", "the bars changed: read again, whole")
    stub.slots[1].spellID = stub.Secret(11)
    Keys.OnEvent("UPDATE_BINDINGS")
    Keys.CastKey("Rend")
    local partial = asked
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    Keys.CastKey("Rend")
    T.truthy(asked > partial, "a fight's end reads it again")
    _G.GetActionInfo = real
    C_Spell.GetSpellName = realName
end)

-- A totem's time was written ten times a second, its string made each time.
T.test("ab speed: a totem's time key changes exactly when its text does", function()
    bars()
    local Totems = stub.actionbars.Totems
    local lastKey, lastText
    local left = 0
    while left < 200000 do
        local key, text = Totems.TimeKey(left), Totems.Time(left)
        if lastKey ~= nil then
            T.eq(key ~= lastKey, text ~= lastText, "at " .. left .. "s: " .. text)
        end
        lastKey, lastText = key, text
        -- Fine steps where the text changes by the second, coarser for hours and days.
        left = left + (left < 4000 and 0.37 or 37)
    end
    T.eq(Totems.TimeKey(nil), 0)
    T.eq(Totems.Time(nil), "")
end)

-- A cooldown event painted every shown button, the empty ones too: on a hunter's
-- or a new character's bars that's most of them, several times a second in a fight.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("ab speed: a cooldown paints no slot that is still empty, every filled one, and a new one at once (" .. game .. ")", function()
        stub.Load({ game = game, actionbars = true, before = function()
            ABW.newWorld({ slots = { [1] = { texture = "a", spellID = 11 } } })
            if game == "retail" then
                -- The mark for passive spells, from a game file the tests don't have.
                stub.TEMPLATES.SpellTypeIconOverlayTemplate = function(f)
                    f.Attach, f.Update = function() end, function() end
                end
            end
        end })
        local B = stub.actionbars.Buttons
        stub.RunTimers()
        cooldowns()
        local painted, real = {}, B.Paint
        B.Paint = function(b, names)
            if not names or names.cooldown then painted[b] = (painted[b] or 0) + 1 end
            return real(b, names)
        end
        local one, two = btn("main", 1), btn("main", 2)
        local function sweeps(b) return b.cooldown.__duration ~= nil or b.cooldown.__cooldown ~= nil end
        stub.EnterCombat()
        stub.RunTimers()
        painted = {}
        cooldowns(); cooldowns()
        stub.FireEvent("SPELL_UPDATE_CHARGES"); stub.RunTimers()
        T.eq(painted[one], 3, "the filled slot, each time")
        painted[one] = nil
        T.isnil(next(painted), "and no empty one")

        -- Filled mid-fight, its cooldown already running.
        stub.slots[2] = { texture = "b", spellID = 12, cooldown = true }
        stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 2)
        T.truthy(sweeps(two), "a new action has its sweep at once")
        -- Emptied while it runs.
        stub.slots[2] = nil
        stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 2)
        T.falsy(sweeps(two), "an emptied one lost it at once")

        -- Filled or emptied with no word of the slot: the next cooldown sees it.
        stub.slots[2] = { texture = "b", spellID = 12, cooldown = true }
        cooldowns()
        T.truthy(sweeps(two), "filled")
        stub.slots[2] = nil
        cooldowns()
        T.falsy(sweeps(two), "emptied")

        -- The bar pages: the same button, another slot, and back.
        stub.slots[14] = { texture = "c", spellID = 13, cooldown = true }
        -- In a fight the game's secure code writes the page, so not blocked.
        local function page(slot)
            stub.combat = false
            two:SetAttribute("action", slot)
            stub.combat = true
        end
        page(14)
        cooldowns()
        T.truthy(sweeps(two), "paged to a filled slot")
        page(2)
        cooldowns()
        T.falsy(sweeps(two), "and back to its empty one")
        B.Paint = real
        stub.LeaveCombat()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

-- A shaman with one totem timer up and the totem bar's first button on its slot
-- (the game's totem buttons are action buttons on slots 133 and up).
local function shaman()
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ class = "SHAMAN", totemSlots = 4, slots = { [133] = { texture = "totem", spellID = 3599 } } })
        MultiCastActionButton1.action = 133
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local tf = TotemFrame
    return DUI, tf, (tf:GetChildren())
end

local function totemEvent(tf) tf:GetScript("OnEvent")(tf, "PLAYER_TOTEM_UPDATE") end

-- Daylight UI's pieces on a timer: the ring round its icon and its own time text.
local function pieces(DUI, timer)
    local ring, time
    for _, child in ipairs({ timer:GetChildren() }) do
        if DUI.Style.GetShell(child) then ring = child end
        if child:GetScript("OnUpdate") then
            for _, region in ipairs({ child:GetRegions() }) do
                if region ~= timer.Duration and region:GetObjectType() == "FontString" then time = region end
            end
        end
    end
    T.truthy(ring and time, "the timer is dressed")
    return ring, time
end

-- Counts the calls of the named methods of one frame or region.
local function tally(n, what, obj, name)
    local real = obj[name]
    n[what] = 0
    obj[name] = function(...)
        n[what] = n[what] + 1
        return real(...)
    end
end

local function edge(DUI, ring)
    local c = DUI.Style.GetShell(ring).opts.borderColor
    return { c[1], c[2], c[3] }
end

T.test("ab speed: a totem event with nothing changed restyles no timer", function()
    local DUI, tf, timer = shaman()
    totemEvent(tf)
    local ring, time = pieces(DUI, timer)
    local n = {}
    tally(n, "ring", ring, "SetPoint")
    tally(n, "time", time, "SetFont")
    tally(n, "game time", timer.Duration, "SetFont")
    tally(n, "sweep", timer.Icon.Cooldown, "SetSwipeTexture")
    totemEvent(tf)
    totemEvent(tf)
    T.eq(n.ring, 0, "the ring stays where it is")
    T.eq(n.time, 0, "the time's font")
    T.eq(n["game time"], 0, "the game's own time's font")
    T.eq(n.sweep, 0, "the sweep")
    -- The game's own time is still taken back from its spot below the icon.
    timer.Duration:ClearAllPoints()
    timer.Duration:SetPoint("TOP", timer, "BOTTOM", 0, 5)
    totemEvent(tf)
    local point, rel, relPoint = timer.Duration:GetPoint(1)
    T.eq(point, "CENTER"); T.eq(rel, timer.Icon.Texture); T.eq(relPoint, "TOP")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ab speed: another totem, a timer the game reuses and a new one are dressed", function()
    local DUI, tf, timer = shaman()
    totemEvent(tf)
    local ring = pieces(DUI, timer)
    local fire = edge(DUI, ring)
    T.rgb(fire, { DUI.Style.Soften(0.9, 0.35, 0.15) }, "fire")
    timer.slot = 2
    totemEvent(tf)
    T.rgb(edge(DUI, ring), { DUI.Style.Soften(0.6, 0.45, 0.25) }, "earth on the same timer")
    -- Every update hands all the timers back to the game's pool and takes them out
    -- again (TotemFrameMixin:Update), so one comes back for any other slot.
    timer:Hide()
    timer:ClearAllPoints()
    timer.slot = 3
    timer:Show()
    timer.Duration:SetFontObject("GameFontNormalSmall")
    totemEvent(tf)
    T.rgb(edge(DUI, ring), { DUI.Style.Soften(0.2, 0.55, 0.95) }, "water once reused")
    local _, size = timer.Duration:GetFont()
    T.eq(size, 11, "and the time in its size again")
    -- A second totem brings a timer never seen before.
    local second = CreateFrame("Button", nil, tf)
    second:SetSize(37, 37)
    second.Icon = CreateFrame("Frame", nil, second)
    second.Icon:SetSize(22, 22)
    second.Icon.Texture = second.Icon:CreateTexture()
    second.Duration = second:CreateFontString()
    second.slot = 1
    totemEvent(tf)
    T.rgb(edge(DUI, (pieces(DUI, second))), fire, "the new one in fire")
    T.rgb(edge(DUI, ring), { DUI.Style.Soften(0.2, 0.55, 0.95) }, "the first keeps water")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ab speed: a new font, outline, scale or timer option restyles the timers at once", function()
    local DUI, tf, timer = shaman()
    totemEvent(tf)
    local ring, time = pieces(DUI, timer)
    local function both(what, i, want)
        for name, fs in pairs({ ours = time, ["the game's"] = timer.Duration }) do
            T.eq((select(i, fs:GetFont())), want, what .. ", " .. name)
        end
    end
    local old = time:GetFont()
    DUI:Set("general", "font", "fira")
    stub.RunTimers()
    T.truthy(DUI.Style.FONTS.fira.file ~= old, "another font")
    both("font", 1, DUI.Style.FONTS.fira.file)
    DUI:Set("general", "textOutline", "THICKOUTLINE")
    stub.RunTimers()
    both("outline", 3, "THICKOUTLINE")
    DUI:Set("ActionBars", "totemTimersTimeSize", 15)
    stub.RunTimers()
    both("time size", 2, 15)
    DUI:Set("ActionBars", "totemTimersTimePos", "bottom")
    stub.RunTimers()
    T.eq((select(3, time:GetPoint(1))), "BOTTOM", "time spot")
    DUI:Set("ActionBars", "totemTimersSwipe", false)
    stub.RunTimers()
    T.falsy(timer.Icon.Cooldown:GetDrawSwipe(), "no sweep")
    DUI:Set("ActionBars", "totemTimersElements", false)
    stub.RunTimers()
    T.isnil(DUI.Style.GetShell(ring).opts.borderColor, "no element colors")

    -- The ring is a whole number of screen pixels, so a new scale moves it.
    local function ringOut() return (select(5, ring:GetPoint(1))) end
    local was = ringOut()
    DUI:Set("ActionBars", "totemTimersSize", 150)
    stub.RunTimers()
    T.near(ringOut(), DUI.Pixel.Px(timer, 2), 0.001, "the size option")
    T.truthy(math.abs(ringOut() - was) > 0.01, "the ring moved")
    tf:SetScale(0.8)
    totemEvent(tf)
    T.near(ringOut(), DUI.Pixel.Px(timer, 2), 0.001, "a scale seen on the next totem")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ab speed: a usable event with the same answer leaves the totem bar's state alone, a new one shows", function()
    shaman()
    local Skin, b = stub.actionbars.Skin, MultiCastActionButton1
    T.truthy(Skin.IsSkinned(b) and b:IsVisible(), "the totem button is up")
    -- The game tints its own button on the event, before the skin answers
    -- (ActionBarActionButtonMixin:UpdateUsable).
    local function usable()
        if stub.slots[133].noMana then b.icon:SetVertexColor(0.5, 0.5, 1) else b.icon:SetVertexColor(1, 1, 1) end
        stub.FireEvent("SPELL_UPDATE_USABLE")
        stub.FireEvent("ACTIONBAR_UPDATE_USABLE")
        stub.RunTimers()
    end
    local function look()
        local r, g, bl = b.icon:GetVertexColor()
        return { b.icon:GetAlpha(), r, g, bl }
    end
    usable()
    local ready = look()
    local n, real = 0, Skin.UpdateState
    Skin.UpdateState = function(btn, ...)
        if btn == b then n = n + 1 end
        return real(btn, ...)
    end
    usable()
    usable()
    local same = n
    T.deq(look(), ready, "still ready")

    n = 0
    stub.slots[133].noMana = true
    usable()
    T.truthy(n >= 1, "out of mana: its state is painted")
    T.truthy(Skin.GetParts(b).noPower, "known as short of mana")
    local short = look()
    T.truthy(short[1] ~= ready[1] or short[2] ~= ready[2], "and it looks it")
    n = 0
    usable()
    same = same + n
    T.deq(look(), short, "the game's own blue is taken off again each time")

    n = 0
    stub.slots[133].noMana = nil
    usable()
    T.truthy(n >= 1, "mana back: painted")
    T.deq(look(), ready, "ready again")
    Skin.UpdateState = real
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(same, 0, "no state painted for an answer it already shows")
end)
