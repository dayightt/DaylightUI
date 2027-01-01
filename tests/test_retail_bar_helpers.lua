-- Two things of retail's that hang on the game's own frames and lists, which
-- Daylight UI takes its bars and unit frames out of: the timers of what a class puts
-- down (TotemFrame, on the game's player frame) and the rotation helpers (Assisted
-- Highlight and the One-Button Assistant). WoW: Forever has its totem timers already
-- and neither helper.
local stub = require("stub")
local ABW = require("abworld")
local RW = require("retailworld")

local function errors() return tostring(stub.errors[1]) end

-- Puts a global (or a field of t) in place until the next stub.Reset.
local function put(t, k, v)
    local was = rawget(t, k)
    stub.onReset = stub.onReset or {}
    table.insert(stub.onReset, 1, function() rawset(t, k, was) end)
    rawset(t, k, v)
end

-- ---------------------------------------------------------------------
-- The timers of totems, guardians and other summons
-- ---------------------------------------------------------------------

local TIMERS = "actionbars.totemtimers"

-- opts: class, spec, game, off (Daylight UI's player frame off), noFrames (the
-- UnitFrames module off), ab (action bar settings).
local function timers(opts)
    local retail = (opts.game or "retail") == "retail"
    local DUI = stub.Load({ game = opts.game or "retail", module = not opts.noFrames, actionbars = true, before = function()
        ABW.newWorld({ class = opts.class or "PALADIN", ab = opts.ab })
        if opts.off then DaylightUIDB.modules.UnitFrames = { player = { enabled = false } } end
        if retail then
            RW.Player({ class = opts.class or "PALADIN", spec = opts.spec or 1 })
            RW.Resources()
        end
    end })
    stub.RunTimers()
    return DUI, stub.actionbars.Totems, _G.TotemFrame
end
local function anchor(f) local _, rel = f:GetPoint(1); return rel end
-- The game's own update after something is put down.
local function putDown(tf)
    tf:GetScript("OnEvent")(tf, "PLAYER_TOTEM_UPDATE")
    tf:Hide(); tf:Show()
    stub.FireEvent("PLAYER_TOTEM_UPDATE")
    stub.RunTimers()
end

T.test("retail timers: they come out from under the hidden player frame, for any class", function()
    for _, class in ipairs({ "PALADIN", "MONK", "DEATHKNIGHT", "SHAMAN", "WARLOCK" }) do
        local DUI, Totems, tf = timers({ class = class })
        T.falsy(PlayerFrame:GetParent():IsShown(), class .. ": the game's player frame is parked")
        T.eq(tf:GetParent(), UIParent, class .. ": the timers aren't on it")
        T.truthy(Totems.TimersOn())
        T.truthy(DUI.Movers.Get(TIMERS).active(), class .. ": a handle in unlock mode")
        putDown(tf)
        T.eq(tf:GetParent(), UIParent, class .. ": nor after the next one goes down")
        T.eq(#stub.errors, 0, class .. ": " .. errors())
    end
end)

T.test("retail timers: a player who keeps the game's player frame keeps them on it, untouched", function()
    for name, opts in pairs({ ["player frame off"] = { off = true }, ["module off"] = { noFrames = true } }) do
        local DUI, Totems, tf = timers(opts)
        T.eq(PlayerFrame:GetParent(), UIParent, name .. ": the game's frame shows")
        T.eq(tf:GetParent(), PlayerFrame, name)
        T.isnil(rawget(tf, "ignoreFramePositionManager"), name .. ": nothing written on it")
        T.falsy(Totems.TimersOn(), name)
        putDown(tf)
        T.eq(tf:GetParent(), PlayerFrame, name .. ": still there after the next one")
        DUI:Set("ActionBars", "totemTimers", false); stub.RunTimers()
        T.eq(tf:GetParent(), PlayerFrame, name .. ": the switch is for Daylight UI's only")
        local m = DUI.Movers.Get(TIMERS)
        T.falsy(m and m.active(), name .. ": no handle")
        T.eq(#stub.errors, 0, name .. ": " .. errors())
    end
end)

-- After a /reload in a fight the unit frames can only park the game's frame once the
-- fight ends, long after the bars were built.
T.test("retail timers: a player frame hidden late takes the timers along after the fight, never in it", function()
    local DUI, Totems, tf = timers({ off = true })
    local hidden = CreateFrame("Frame")
    hidden:Hide()
    PlayerFrame:SetParent(hidden)
    stub.EnterCombat()
    stub.FireEvent("PLAYER_TOTEM_UPDATE"); stub.RunTimers()
    T.eq(tf:GetParent(), PlayerFrame, "left alone in the fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(tf:GetParent(), UIParent, "taken once it ends")
    T.truthy(Totems.TimersOn())
    T.truthy(DUI.Movers.Get(TIMERS).active())
    T.eq(#stub.errors, 0, errors())
end)

T.test("retail timers: switched off they hide, and come back with the switch", function()
    local DUI, _, tf = timers({ ab = { totemTimers = false } })
    T.eq(tf:GetParent(), stub.actionbars.Hide.parent)
    T.falsy(DUI.Movers.Get(TIMERS).active())
    DUI:Set("ActionBars", "totemTimers", true); stub.RunTimers()
    T.eq(tf:GetParent(), UIParent)
end)

T.test("retail timers: they sit above the class resource, and follow it", function()
    local DUI, _, tf = timers({ class = "PALADIN", spec = 3 })
    local row = _G.DaylightUIResource_holyPower.resourceRow
    DUI:Set("UnitFrames", "resources.holyPower.enabled", true); stub.RunTimers()
    T.eq(anchor(tf), row, "above Holy Power, not over it")
    DUI:Set("UnitFrames", "resources.holyPower.side", "below"); stub.RunTimers()
    T.eq(anchor(tf), _G.DaylightUIFrame_player, "the row is under the frame: right above the frame")
    DUI:Set("UnitFrames", "resources.holyPower.side", "above"); stub.RunTimers()
    T.eq(anchor(tf), row)
    DUI:Set("UnitFrames", "resources.holyPower.enabled", false); stub.RunTimers()
    T.eq(anchor(tf), _G.DaylightUIFrame_player, "no row")
    T.eq(#stub.errors, 0, errors())
end)

T.test("retail timers: a spec swap moves them to the new spec's row", function()
    local DUI, _, tf = timers({ class = "MONK", spec = 2 })
    DUI:Set("UnitFrames", "resources.chi.enabled", true); stub.RunTimers()
    T.eq(anchor(tf), _G.DaylightUIFrame_player, "a Mistweaver has no chi")
    RW.SetSpec(3)
    T.eq(anchor(tf), _G.DaylightUIResource_chi.resourceRow, "a Windwalker has")
    RW.SetSpec(2)
    T.eq(anchor(tf), _G.DaylightUIFrame_player)
    T.eq(#stub.errors, 0, errors())
end)

T.test("retail timers: a saved spot beats the default one", function()
    local DUI, _, tf = timers({})
    DUI.DB.Positions()[TIMERS] = { 120, -40 }
    putDown(tf)
    T.eq(anchor(tf), UIParent)
end)

T.test("retail timers: a summon in a fight shows the game's own time while its times are secret", function()
    local _, _, tf = timers({ class = "DEATHKNIGHT" })
    put(_G, "GetTotemInfo", function()
        return stub.Secret(true), stub.Secret("Ghoul"), stub.Secret(100), stub.Secret(60), stub.Secret(1)
    end)
    stub.EnterCombat()
    putDown(tf)
    T.eq(tf:GetParent(), UIParent, "still out in the open")
    T.eq(select(1, tf:GetChildren()).Duration:GetAlpha(), 1, "the game's text, which may show a secret")
    T.eq(#stub.errors, 0, errors())
end)

T.test("retail timers: no element colors, since a slot is no element there", function()
    local DUI, _, tf = timers({ class = "SHAMAN" })
    local shell
    for _, child in ipairs({ select(1, tf:GetChildren()):GetChildren() }) do shell = shell or DUI.Style.GetShell(child) end
    T.truthy(shell, "dressed like the buffs")
    T.isnil(shell.opts.borderColor)
end)

local function row(key)
    local seen = {}
    local function walk(t)
        if type(t) ~= "table" or seen[t] then return end
        seen[t] = true
        if rawget(t, "key") == key and rawget(t, "type") ~= nil then return t end
        for _, v in pairs(t) do
            local hit = walk(v)
            if hit then return hit end
        end
    end
    return walk(stub.actionbars.OPTIONS)
end

T.test("retail timers: their card is in the options, without the element row", function()
    -- Rows show while their bar is the one picked, which a jump to one does.
    local DUI = timers({})
    DUI.OptionsPanel.Show("ActionBars.barlayout"); DUI.OptionsPanel.JumpTo({ "totemTimers" })
    T.falsy(row("totemTimers").hidden())
    T.truthy(row("totemTimersElements").hidden())
    DUI = timers({ game = "forever", class = "SHAMAN" })
    DUI.OptionsPanel.Show("ActionBars.barlayout"); DUI.OptionsPanel.JumpTo({ "totemTimers" })
    T.falsy(row("totemTimersElements").hidden(), "Forever keeps it")
end)

T.test("forever timers: as before, right above the player frame with their element color", function()
    local DUI, Totems, tf = timers({ game = "forever", class = "SHAMAN" })
    T.truthy(Totems.TimersOn())
    T.eq(tf:GetParent(), UIParent)
    T.eq(anchor(tf), _G.DaylightUIFrame_player)
    local shell
    for _, child in ipairs({ select(1, tf:GetChildren()):GetChildren() }) do shell = shell or DUI.Style.GetShell(child) end
    T.truthy(shell.opts.borderColor, "slot 1 is fire")
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- The rotation helpers
-- ---------------------------------------------------------------------

-- The game's side of both (AssistedCombatManager.lua, ActionButton.lua and
-- ActionButtonSpellAlerts.lua, live). What it does to a button it knows is played
-- too, so a second light on one of Daylight UI's shows up here.
local G
local function gameSide(on)
    G = { on = on == true, next = nil, rotation = {}, rings = {} }
    local C, info = _G.C_ActionBar, _G.GetActionInfo
    put(_G, "GetActionInfo", function(slot)
        local s = stub.slots[slot]
        if s and s.assistant then return "spell", s.spellID, "assistedcombat" end
        return info(slot)
    end)
    put(C, "IsAssistedCombatAction", function(slot) local s = stub.slots[slot]; return s ~= nil and s.assistant == true end)
    -- Only the game's own code may call it (a player's error, retail 12.1.7).
    put(C, "ForceUpdateAction", function() stub.SecureOnly("ForceUpdateAction()") end)
    put(_G, "GetCVarBool", function(name) return name == "assistedCombatHighlight" and G.on end)
    put(_G.C_Spell, "GetSpellTexture", function(id) return 1000 + id end)
    put(_G, "C_AssistedCombat", { GetNextCastSpell = function(visible)
        if not visible then return G.assist end
        G.asked = (G.asked or 0) + 1; return G.next end })
    local M = {}
    function M:IsRotationSpell(id) return G.rotation[id] == true end
    function M:GetUpdateRate() return 0.1 end
    function M:IsAssistedHighlightActive() return G.on end
    -- A slot change hands the button to the manager, ours too.
    function M:OnActionChanged(b)
        if not G.on then return end
        local _, id = _G.GetActionInfo(b.action)
        if id ~= G.next then return end
        local ring = rawget(b, "AssistedCombatHighlightFrame")
        if not ring then
            ring = CreateFrame("Frame", nil, b)
            b.AssistedCombatHighlightFrame = ring
            G.rings[#G.rings + 1] = ring
        end
        ring:Show()
    end
    put(_G, "AssistedCombatManager", M)
    if stub.game == "retail" then EventRegistry:RegisterCallback("ActionButton.OnActionChanged", M.OnActionChanged, M) end
    MainActionBar.GetEndCapsFrameLevel = function() return 500 end
    -- The mark for passive and other spell types, from a game file the tests don't fetch.
    stub.TEMPLATES.SpellTypeIconOverlayTemplate = function(f)
        f.Attach, f.Update = function() end, function() end
    end
    -- The assistant's frame, with the game's own code.
    stub.TEMPLATES.ActionBarButtonAssistedCombatRotationTemplate = function(f)
        Mixin(f, ActionBarButtonAssistedCombatRotationFrameMixin)
        f:Hide()
        f.InactiveTexture, f.ActiveFrame = f:CreateTexture(), CreateFrame("Frame", nil, f)
        f.ActiveFrame.GlowAnim = f.ActiveFrame:CreateAnimationGroup()
        f.SpellActivationAlert = false
        for _, script in ipairs({ "OnShow", "OnHide", "OnEvent", "OnUpdate" }) do f:SetScript(script, f[script]) end
        f.EvaluateTutorials = function() end      -- a tip that points at the game's own bars
        f:OnLoad()
    end
    local function alertOn(parent)
        local a = CreateFrame("Frame", nil, parent)
        a.ProcStartFlipbook, a.ProcLoopFlipbook, a.ProcAltGlow = a:CreateTexture(), a:CreateTexture(), a:CreateTexture()
        a.ProcAltGlow:Hide()
        return a
    end
    put(_G, "ActionButtonSpellAlertManager", {
        ShowAlert = function(_, b)
            local host = b
            if C.IsAssistedCombatAction(b.action) then host = b.AssistedCombatRotationFrame end
            if not host.SpellActivationAlert or type(host.SpellActivationAlert) == "function" then host.SpellActivationAlert = alertOn(host) end
            host.SpellActivationAlert:Show()
        end,
        HideAlert = function(_, b)
            local f = b.AssistedCombatRotationFrame
            local a, c = rawget(b, "SpellActivationAlert"), f and f.SpellActivationAlert
            if a then a:Hide() end
            if c then c:Hide() end
        end,
    })
end

local SLOTS = function()
    return { [1] = { texture = "a", spellID = 100 }, [2] = { texture = "b", spellID = 200 }, [3] = { texture = "m", macro = 7 },
             [13] = { texture = "c", spellID = 300 }, [14] = { texture = "a", spellID = 100 } }
end
local function bars(opts)
    opts = opts or {}
    stub.Load({ game = opts.game or "retail", actionbars = true, before = function()
        ABW.newWorld({ slots = SLOTS() })
        gameSide(opts.on)
        if opts.before then opts.before() end
        if opts.next then G.next = opts.next end
    end })
    stub.macroSpells[7] = 200
    stub.RunTimers()
    return stub.actionbars
end
local function btn(i) return _G["DaylightUIBar1Button" .. i] end
local function say(event, ...) EventRegistry:TriggerEvent("AssistedCombatManager." .. event, ...); stub.RunTimers() end
local function suggest(id) G.next = id; say("OnAssistedHighlightSpellChange") end
local function switch(on) G.on = on; say("OnSetUseAssistedHighlight", on) end
-- The client's own word on it turns with the fight's start.
local function fight() stub.units.player = stub.units.player or {}; stub.units.player.combat = true; stub.EnterCombat(); stub.RunTimers() end
local function border(i) return stub.actionbars.Skin.GetParts(btn(i)).borderState == "mark" end
local function ring(i) return stub.actionbars.CdmEffects.GlowShown(btn(i)) end

T.test("assisted highlight: the suggested spell lights on Daylight UI's bars, and moves with the suggestion", function()
    bars({ on = true, next = 100 })
    T.truthy(border(1), "lit from the login on")
    T.falsy(border(2))
    T.falsy(ring(1), "out of a fight nothing turns, like the game's")
    stub.EnterCombat(); stub.RunTimers()
    T.truthy(ring(1), "the ring turns in a fight")
    suggest(200)
    T.falsy(border(1)); T.falsy(ring(1), "the last one goes dark")
    T.truthy(ring(2)); T.truthy(ring(3), "a macro casting it too")
    suggest(nil)
    T.falsy(ring(2)); T.falsy(border(2), "no suggestion: nothing lit")
    suggest(100)
    stub.LeaveCombat(); stub.RunTimers()
    T.falsy(ring(1)); T.truthy(border(1), "still lit after the fight, and still")
    T.eq(#stub.errors, 0, errors())
end)

T.test("assisted highlight: with the game's setting off nothing lights, listens or asks", function()
    local AB = bars({ on = false, next = 100 })
    local A = AB.Buttons.Assist
    T.falsy(border(1))
    fight(); suggest(200)
    T.falsy(ring(1)); T.falsy(ring(2))
    T.isnil(A.frame, "no frame made")
    T.isnil(G.asked, "the game never asked")
    switch(true)
    T.truthy(ring(2), "switched on in a fight: lit at once")
    T.isnil(A.frame:GetScript("OnUpdate"), "events only, no work per frame")
    switch(false)
    T.falsy(ring(2)); T.falsy(border(2), "off: dark again")
    local asked = G.asked
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(G.asked, asked, "and it stops listening")
    T.eq(#stub.errors, 0, errors())
end)

T.test("assisted highlight: a page change moves the light, with only one light on a button", function()
    bars({ on = true, next = 100 })
    stub.EnterCombat(); stub.RunTimers()
    stub.SetConditions({ combat = true, ["bar:2"] = true }); stub.RunTimers()
    T.eq(btn(2):GetAttribute("action"), 14, "page two")
    T.falsy(ring(1), "another spell on page two"); T.truthy(ring(2), "the spell's button there")
    for _, r in ipairs(G.rings) do T.falsy(r:IsVisible(), "none of the game's own rings on screen") end
    T.falsy(btn(2).AssistedCombatHighlightFrame:IsVisible())
    T.eq(#stub.errors, 0, errors())
end)

T.test("assisted highlight: a slot changed after the suggestion lights, a secret one lights nothing", function()
    bars({ on = true, next = 500 })
    T.falsy(border(1))
    stub.slots[1] = { texture = "z", spellID = 500 }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 1); stub.RunTimers()
    T.truthy(border(1), "dropped on the bar after it was suggested")
    stub.EnterCombat()
    suggest(stub.Secret(100))
    T.falsy(border(1)); T.falsy(ring(1))
    T.eq(#stub.errors, 0, errors())
end)

T.test("assisted highlight: a rotation spell's proc turns soft while the highlight is on", function()
    bars({ on = true, next = 200 })
    G.rotation[100] = true
    stub.overlay[100] = true
    stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 100); stub.RunTimers()
    local a = btn(1).SpellActivationAlert
    T.truthy(a:IsShown()); T.truthy(a.ProcAltGlow:IsShown(), "the soft glow")
    T.falsy(a.ProcLoopFlipbook:IsShown(), "the suggestion stands out")
    switch(false)
    T.falsy(a.ProcAltGlow:IsShown()); T.truthy(a.ProcLoopFlipbook:IsShown(), "the full proc again")
    T.eq(#stub.errors, 0, errors())
end)

T.test("one-button assistant: dropped on a bar it keeps showing the next spell, with its proc", function()
    bars()
    T.isnil(btn(4).AssistedCombatRotationFrame)
    stub.slots[4] = { texture = "mark", spellID = 900, assistant = true }
    G.assist = 100
    stub.overlay[900] = true
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 4); stub.RunTimers()
    local f = btn(4).AssistedCombatRotationFrame
    T.truthy(f, "the game's frame that asks for the next spell"); T.truthy(f:IsShown())
    T.eq(#stub.errors, 0, errors())
    T.truthy(f.SpellActivationAlert, "a proc goes on it")
    stub.EnterCombat()
    T.eq(btn(4).icon:GetTexture(), C_Spell.GetSpellTexture(100), "the first suggestion, not the slot's own mark")
    G.assist = 200      -- no event from the game for this one
    stub.RunOnUpdate(f, 1); stub.RunTimers()
    T.eq(btn(4).icon:GetTexture(), C_Spell.GetSpellTexture(200), "the next spell's icon")
    G.assist = nil
    stub.RunOnUpdate(f, 1); stub.RunTimers()
    T.eq(btn(4).icon:GetTexture(), "mark", "nothing to suggest: the assistant's own mark")
    stub.slots[4] = { texture = "b", spellID = 200 }
    stub.overlay[200] = true
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 4); stub.RunTimers()
    T.falsy(f:IsShown(), "another spell in its place: gone")
    local a = rawget(btn(4), "SpellActivationAlert")
    T.truthy(a and a:IsShown(), "and that spell's own proc is on the button")
    T.eq(#stub.errors, 0, errors())
end)

-- The game's code makes the frame itself when a button's slot number changes, and
-- slot 1 may hold the assistant already as the buttons are made.
T.test("one-button assistant: the game's own refresh never runs, however its frame got there", function()
    bars({ before = function() stub.slots[1] = { texture = "mark", spellID = 900, assistant = true } end })
    for i = 1, 12 do
        local f = btn(i).AssistedCombatRotationFrame
        if type(f) == "table" and f:IsShown() then stub.RunOnUpdate(f, 1) end
    end
    stub.slots[14] = { texture = "mark", spellID = 900, assistant = true }
    btn(2):SetAttribute("action", 14)
    btn(2).action = 14
    btn(2):UpdateAssistedCombatRotationFrame()      -- what its slot change runs
    stub.RunOnUpdate(btn(2).AssistedCombatRotationFrame, 1)
    stub.RunTimers()
    T.eq(#stub.errors, 0, errors())
end)

T.test("one-button assistant: refreshing during a cast never starts the game's cast fill", function()
    bars()
    stub.slots[4] = { texture = "one", spellID = 900, assistant = true }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 4); stub.RunTimers()
    put(_G, "UnitCastingInfo", function(u)
        if u == "player" then return "Cast", "Cast", 1, 0, 1000, false, "guid", false, 900 end
    end)
    local fills = 0
    btn(4).PlaySpellCastAnim = function() fills = fills + 1 end
    stub.RunOnUpdate(btn(4).AssistedCombatRotationFrame, 1); stub.RunTimers()
    T.eq(fills, 0)
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever: neither helper exists on the bars", function()
    local AB = bars({ game = "forever", on = true, next = 100 })
    T.isnil(AB.Buttons.Assist)
    suggest(100)
    T.falsy(border(1)); T.falsy(ring(1))
    for _, p in ipairs(AB.Buttons.PAINTERS) do T.truthy(p.name ~= "suggest" and p.name ~= "assistant", p.name) end
    T.isnil(rawget(btn(1), "AssistedCombatHighlightFrame"))
end)
