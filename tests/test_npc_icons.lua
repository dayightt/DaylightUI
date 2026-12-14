local stub = require("stub")

-- NPC icons: what an NPC shows on a frame set to Icon (Daylight UI's creature
-- icons or a plugin's, picked on the Portrait Icons page). A frame set to 2D or
-- 3D always shows that.

local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    return DUI, ns
end

local function show(ns, unit, data)
    stub.units[unit] = data
    local f = ns.frames[unit]
    f.portrait.icon.__portraitUnit = nil
    f.portrait.model.__modelUnit = nil
    ns.UF.UpdateAll(f, true)
    return f, f.portrait.icon
end

local function set(DUI, key, v)
    DUI:Set("UnitFrames", key, v)
    stub.RunTimers()
end

local WOLF = { name = "Wolf", isPlayer = false, reaction = 2, creatureType = "Beast", creatureTypeID = 1 }
local function wolf() local t = {}; for k, v in pairs(WOLF) do t[k] = v end; return t end

T.test("npc portraits: a foe shows its creature type's cell, mirrored at the frame's right end", function()
    local DUI, ns = login()
    local f, icon = show(ns, "target", wolf())
    local mirror = f.spec.slant == "left"
    T.eq(icon.__texture, DUI.MEDIA .. (mirror and "npc\\sheet-flip.png" or "npc\\sheet.png"))
    T.eq(icon.__cell, 1, "beast is cell 1")
    T.eq(icon.__sheet[1], 4); T.eq(icon.__sheet[2], 4)
    T.falsy(icon.__wholeSheet, "the cell size is given, or the whole sheet draws")
    T.eq(icon.__portraitUnit, nil, "not the face")
    T.truthy(icon:IsShown())
    T.falsy(f.portrait.model:IsShown())
    T.eq(icon:GetWidth(), f.portrait.classSize, "sized like a class icon")
end)

T.test("npc portraits: friendly NPCs get the friendly icon", function()
    local DUI, ns = login()
    local _, icon = show(ns, "target", { name = "Innkeeper", isPlayer = false, reaction = 5,
        creatureType = "Humanoid", creatureTypeID = 7 })
    T.eq(icon.__texture, DUI.MEDIA .. "npc\\friendly.png")
end)

T.test("npc portraits: a secret creature type still picks its cell, an unknown one the hostile icon", function()
    local _, ns = login()
    local secret = stub.Secret(6)
    local _, icon = show(ns, "target", { name = "Ghoul", isPlayer = false, reaction = 2,
        creatureType = stub.Secret("Undead"), creatureTypeID = secret })
    T.eq(icon.__cell, secret, "the secret goes straight to the sheet")
    _, icon = show(ns, "target", { name = "Thing", isPlayer = false, reaction = 2 })
    T.eq(icon.__cell, 10, "no type: the plain hostile icon")
    _, icon = show(ns, "target", { name = "Odd", isPlayer = false, reaction = 2, creatureTypeID = 40 })
    T.eq(icon.__cell, 10, "a type past the sheet: hostile")
end)

T.test("npc portraits: the pick works with any class icon style, and players keep their class icon", function()
    local DUI, ns = login()
    set(DUI, "portraits.icons", "game")
    local _, icon = show(ns, "target", wolf())
    T.eq(icon.__cell, 1, "Classic class icons, Daylight UI's NPC icons")
    set(DUI, "portraits.icons", "daylight")
    _, icon = show(ns, "target", { name = "Bob", isPlayer = true, class = "MAGE", reaction = 2 })
    T.eq(icon.__texture, DUI.MEDIA .. "class\\mage.tga")
end)

T.test("npc portraits: 2D and 3D on a frame always win over the NPC icons, the pet's too", function()
    local DUI, ns = login()
    for _, unit in ipairs({ "target", "pet" }) do
        set(DUI, unit .. ".height", 40)
        set(DUI, unit .. ".portrait", "2d")
        local f, icon = show(ns, unit, wolf())
        T.eq(icon.__portraitUnit, unit, unit .. ": its face")
        T.falsy(f.portrait.model:IsShown())
        set(DUI, unit .. ".portrait", "3d")
        f, icon = show(ns, unit, wolf())
        T.truthy(f.portrait.model:IsShown(), unit .. ": its model")
        T.eq(f.portrait.model.__modelUnit, unit)
        T.falsy(icon:IsShown())
        set(DUI, unit .. ".portrait", "class")
        f, icon = show(ns, unit, wolf())
        T.truthy(icon.__texture:find("npc\\", 1, true), unit .. ": the NPC icon")
        T.falsy(f.portrait.model:IsShown())
    end
end)

T.test("npc portraits: off, every frame shows NPCs its own way", function()
    local DUI, ns = login()
    set(DUI, "portraits.npc", false)
    local f, icon = show(ns, "target", wolf())
    T.eq(icon.__portraitUnit, "target", "a class icon frame: the face")
    set(DUI, "target.portrait", "3d")
    f = show(ns, "target", wolf())
    T.truthy(f.portrait.model:IsShown(), "a 3D frame: the model")
end)

T.test("npc portraits: an NPC turning hostile swaps to its creature icon", function()
    local DUI, ns = login()
    local _, icon = show(ns, "target", { name = "Guard", isPlayer = false, reaction = 5, creatureTypeID = 7 })
    T.eq(icon.__texture, DUI.MEDIA .. "npc\\friendly.png")
    stub.units.target.reaction = 2
    stub.FireEvent("UNIT_FACTION", "target")
    T.eq(icon.__cell, 7, "humanoid")
    T.truthy(icon.__texture:find("npc\\sheet", 1, true))
end)

T.test("npc portraits: a player's 3D model isn't reset by a flag change", function()
    local DUI, ns = login()
    set(DUI, "target.portrait", "3d")
    local f = show(ns, "target", { name = "Bob", isPlayer = true, class = "MAGE", reaction = 2 })
    f.portrait.model.__modelUnit = nil
    stub.units.target.reaction = 5
    stub.FireEvent("UNIT_FACTION", "target")
    T.eq(f.portrait.model.__modelUnit, nil, "no SetUnit: the model would flicker")
end)

-- In a battleground an enemy too far away has no model to load: SetUnit leaves the one
-- already there, so a gnome wore the last target's orc.
T.test("portraits: a 3D portrait never keeps the last target's model", function()
    local DUI, ns = login()
    set(DUI, "target.portrait", "3d")
    local f = show(ns, "target", { name = "Orc", isPlayer = true, class = "WARRIOR", reaction = 2 })
    local m = f.portrait.model
    T.truthy(m:IsShown(), "near: the model")
    f = show(ns, "target", { name = "Gnome", isPlayer = true, class = "MAGE", reaction = 2, visible = false })
    T.falsy(m:IsShown(), "too far for a model: not the last one")
    T.truthy(f.portrait.icon:IsShown(), "the face instead")
    T.eq(f.portrait.icon.__portraitUnit, "target")
    local cleared = 0
    m.ClearModel = function() cleared = cleared + 1 end
    f = show(ns, "target", { name = "Gnome", isPlayer = true, class = "MAGE", reaction = 2, guid = "Player-1-GNOME" })
    T.truthy(m:IsShown(), "in sight again: the model")
    T.truthy(cleared > 0, "the old model goes first, in case the new one is still loading")
    local once = cleared
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "target")
    T.eq(cleared, once, "the same one refreshed: no blink")
    m.SetUnit = function() return false end
    f = show(ns, "target", { name = "Elf", isPlayer = true, class = "MAGE", reaction = 2 })
    T.falsy(m:IsShown(), "the game says it couldn't: the face")
end)

T.test("npc portraits: a plugin's icons join the pick, and a pick whose plugin is gone shows Daylight UI's", function()
    local DUI, ns = login()
    local me = DaylightUI.API.For("Girls")
    T.eq(me.AddNpcPortraits("bad", { label = "Bad" }), false, "no pictures")
    local dir = "Interface\\AddOns\\Girls\\"
    T.eq(me.AddNpcPortraits("girls", { label = "Girls", friendly = dir .. "friend.png",
        foes = dir .. "foes.png", foesMirror = dir .. "foes-flip.png", size = 256 }), true)
    local values, order = ns.UF.NpcLookChoices()
    T.deq(order, { "daylight", "daylightbare", "Girls:girls" })
    T.eq(values["Girls:girls"], "Girls")
    set(DUI, "portraits.npcLook", "Girls:girls")
    local f, icon = show(ns, "target", wolf())
    local mirror = f.spec.slant == "left"
    T.eq(icon.__texture, dir .. (mirror and "foes-flip.png" or "foes.png"))
    T.eq(icon.__cell, 1)
    T.eq(icon.__sheet[3], 256)
    _, icon = show(ns, "target", { name = "Innkeeper", isPlayer = false, reaction = 5 })
    T.eq(icon.__texture, dir .. "friend.png")
    set(DUI, "portraits.npcLook", "Gone:girls")
    _, icon = show(ns, "target", wolf())
    T.truthy(icon.__texture:find("npc\\sheet", 1, true), "Daylight UI's icons stand in")
    values = ns.UF.NpcLookChoices()
    T.truthy(values["Gone:girls"], "a saved pick still reads in the menu")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("npc portraits: a plugin's icons without a mirrored sheet aren't mirrored", function()
    local DUI, ns = login()
    DaylightUI.API.For("Plain").AddNpcPortraits("p", { label = "Plain", friendly = "f.png", foes = "s.png", size = 128 })
    set(DUI, "portraits.npcLook", "Plain:p")
    local _, icon = show(ns, "target", wolf())
    T.eq(icon.__texture, "s.png")
    T.eq(icon.__sheet[3], 128)
end)

T.test("npc portraits: a backdrop style shows the pick too", function()
    local DUI, ns = login()
    ns.STYLES.card = { label = "card", desc = "card", backdrop = true }
    ns.STYLE_ORDER[#ns.STYLE_ORDER + 1] = "card"
    ns.SetStyle("look.style", "card")
    stub.RunTimers()
    stub.units.target = wolf()
    local f = ns.frames.target
    ns.UF.UpdateAll(f, true)
    T.truthy(f.backdrop.art.__texture:find("npc\\sheet", 1, true))
    T.falsy(f.backdrop.model:IsShown())
    set(DUI, "target.portrait", "3d")
    ns.UF.UpdateAll(f, true)
    T.truthy(f.backdrop.model:IsShown(), "3D: the model")
    T.eq(f.backdrop.model.__modelUnit, "target")
end)

T.test("npc portraits: profiles from before keep what NPCs showed", function()
    local _, ns = login()
    T.eq(ns.DEFAULTS.portraits.npc, true, "on for new profiles")
    T.eq(ns.DEFAULTS.portraits.npcLook, "daylight")
    local old = { modules = { UnitFrames = { groupFrames = 29 } }, positions = {}, general = {} }
    ns.UpgradeGroupFrames(old)
    T.eq(old.modules.UnitFrames.portraits.npc, false, "faces, as before")
    -- The Chibi plugin's style already drew its NPC girls on class icon frames.
    local chibi = { modules = { UnitFrames = { groupFrames = 29, portraits = { icons = "chibi" } } }, positions = {}, general = {} }
    ns.UpgradeGroupFrames(chibi)
    local pt = chibi.modules.UnitFrames.portraits
    T.eq(pt.npc, true); T.eq(pt.npcLook, "ChibiPortraits:chibi")
    -- With a 2D or 3D frame it would change that frame's NPCs: kept off.
    local mixed = { modules = { UnitFrames = { groupFrames = 29, portraits = { icons = "chibi" }, focus = { portrait = "3d" } } },
        positions = {}, general = {} }
    ns.UpgradeGroupFrames(mixed)
    T.eq(mixed.modules.UnitFrames.portraits.npc, false)
    local fresh = { modules = {}, positions = {}, general = {} }
    ns.UpgradeGroupFrames(fresh)
    pt = fresh.modules.UnitFrames.portraits
    T.truthy(pt == nil or pt.npc == nil, "a new profile gets the default")
end)

-- At login the saved profile is already filled with today's defaults when the
-- upgrade runs, so a bare table (above) isn't what a real player brings.
-- The release snapshot loads every module, and the fake game lacks a few of the
-- other modules' game calls: only the unit frames' own errors count here.
local function ufError()
    for _, e in ipairs(stub.errors) do
        if tostring(e):find("UnitFrames", 1, true) then return tostring(e) end
    end
end

local function savedFrom(groupFrames)
    local data = require("release_data")
    local function copy(v)
        if type(v) ~= "table" then return v end
        local out = {}
        for k, x in pairs(v) do out[k] = copy(x) end
        return out
    end
    local saved = copy(data.saved)
    local uf = saved.profileData["DPS/Tank"].modules.UnitFrames
    T.truthy(uf.groupFrames >= 30, "the snapshot is from 2.8 or later")
    uf.groupFrames = groupFrames
    return saved
end

T.test("npc portraits: a player from 2.7 logging in keeps each frame's own portrait for NPCs", function()
    -- Where 2.7 left the counter: step 30 (NPC portraits) hasn't run.
    local DUI = require("release_check").Load(savedFrom(29))
    local ns = DUI:GetModule("UnitFrames").ns
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), false, "NPC portraits stay off, as before 2.8")
    T.eq(DUI.DB.Active().modules.UnitFrames.groupFrames, #ns.UPGRADE_STEPS)
    local f = ns.frames.target
    stub.units.target = wolf()
    ns.UF.UpdateAll(f, true)
    T.isnil(ns.UF.NpcLook(f, "target"), "the target's own portrait setting draws the wolf")
    T.isnil(ufError(), ufError())
end)

-- 2.8's step 30 already ran on these and left NPC portraits on. The core's
-- one-time 2.8 change saved the experience bar's empty switch off in every
-- profile from before 2.8: that tells them from a profile made in 2.8.
local function from27(saved)
    local mods = saved.profileData["DPS/Tank"].modules
    mods.InfoPanel = mods.InfoPanel or {}
    mods.InfoPanel.xp = { hideEmpty = false }
    return mods.UnitFrames
end

T.test("npc portraits: a 2.7 profile that already ran 2.8 gets NPC portraits back off", function()
    local saved = savedFrom(30)
    from27(saved)
    local DUI = require("release_check").Load(saved)
    local ns = DUI:GetModule("UnitFrames").ns
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), false, "each frame's own portrait again")
    local f = ns.frames.target
    stub.units.target = wolf()
    ns.UF.UpdateAll(f, true)
    T.isnil(ns.UF.NpcLook(f, "target"))
    T.isnil(ufError(), ufError())
end)

T.test("npc portraits: a 2.7 profile whose player picked an NPC look in 2.8 keeps it", function()
    local saved = savedFrom(30)
    from27(saved).portraits = { npcLook = "3d" }
    local DUI = require("release_check").Load(saved)
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), true, "their own pick stays on")
    T.eq(DUI:Get("UnitFrames", "target.npcFace"), "3d", "its NPCs still show their model")
    -- One who turned them off stays off.
    saved = savedFrom(30)
    from27(saved).portraits = { npc = false }
    DUI = require("release_check").Load(saved)
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), false)
    T.eq(DUI:Get("UnitFrames", "portraits.npcLook"), "daylight")
end)

T.test("npc portraits: a profile made in 2.8 keeps NPC portraits on", function()
    local DUI = require("release_check").Load(savedFrom(30))
    local ns = DUI:GetModule("UnitFrames").ns
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), true)
    T.eq(DUI:Get("UnitFrames", "portraits.npcLook"), "daylight")
    T.eq(DUI.DB.Active().modules.UnitFrames.groupFrames, #ns.UPGRADE_STEPS, "the new step ran on it")
end)

-- 2.8 let the NPC pick override every frame. Each frame's own menu wins now, so
-- a frame that showed NPCs another way keeps it until its menu is used.
local function from282(portraits, frames)
    local saved = savedFrom(31)
    local uf = saved.profileData["DPS/Tank"].modules.UnitFrames
    uf.portraits = portraits
    for id, mode in pairs(frames) do
        uf[id] = type(uf[id]) == "table" and uf[id] or {}
        uf[id].portrait, uf[id].height, uf[id].enabled = mode, 40, true
    end
    local DUI = require("release_check").Load(saved)
    return DUI, DUI:GetModule("UnitFrames").ns
end

T.test("npc portraits: a 2.8.2 player's NPCs look the same until they use the frame's menu", function()
    local DUI, ns = from282(nil, { target = "3d", pet = "2d", focus = "class" })
    for _, unit in ipairs({ "target", "pet", "focus" }) do
        local f, icon = show(ns, unit, wolf())
        T.truthy(icon.__texture:find("npc\\", 1, true), unit .. " keeps its NPC icon")
        T.truthy(icon:IsShown())
        T.falsy(f.portrait.model:IsShown())
    end
    T.isnil(DUI:Get("UnitFrames", "focus.npcFace"), "nothing to keep on a frame that shows icons anyway")
    local page, item = DUI.InstallerPages.Find("UnitFrames", "pet.portrait")
    DUI.Options.Set(page, item, "2d")
    stub.RunTimers()
    local _, icon = show(ns, "pet", wolf())
    T.eq(icon.__portraitUnit, "pet", "picking 2D, even again, shows its face")
    T.eq(DUI:Get("UnitFrames", "target.npcFace"), "icons", "the target waits for its own pick")
    T.isnil(ufError(), ufError())
end)

T.test("npc portraits: a 2.8.2 player with 2D or 3D for every NPC keeps it", function()
    local DUI, ns = from282({ npcLook = "3d" }, { target = "class", focus = "2d", pet = "3d" })
    for _, unit in ipairs({ "target", "focus", "pet" }) do
        local f = show(ns, unit, wolf())
        T.truthy(f.portrait.model:IsShown(), unit .. " keeps the model")
    end
    T.eq(DUI:Get("UnitFrames", "portraits.npcLook"), "daylight")
    T.isnil(ufError(), ufError())
end)

T.test("npc portraits: a 2.8.2 player with NPC portraits off keeps faces on Icon frames", function()
    local DUI, ns = from282({ npc = false, npcLook = "3d" }, { target = "class", pet = "3d" })
    local _, icon = show(ns, "target", wolf())
    T.eq(icon.__portraitUnit, "target")
    T.truthy(show(ns, "pet", wolf()).portrait.model:IsShown())
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), false)
    T.isnil(ufError(), ufError())
end)

T.test("npc portraits: a new profile has nothing to keep", function()
    local _, ns = login()
    local p = { modules = {}, positions = {}, general = {} }
    ns.UpgradeGroupFrames(p)
    for id, cfg in pairs(p.modules.UnitFrames) do
        if type(cfg) == "table" then T.isnil(cfg.npcFace, id) end
    end
end)

T.test("swing timer: a player from 2.6.2 logging in keeps one color for every queued attack", function()
    -- Where 2.6.2 left the counter: step 29 (Cleave's own color) hasn't run.
    local DUI = require("release_check").Load(savedFrom(28))
    T.eq(DUI:Get("UnitFrames", "swing.cleaveOwn"), false, "Cleave keeps the queued color")
    T.isnil(ufError(), ufError())
end)

-- The same trap in older unit frame steps: each setting below came with its
-- step, so at a real login the default was already filled in and the step
-- kept it. A player updating from that far back gets what the step meant.
T.test("upgrade steps 6, 8, 14 and 24 work on a profile filled with defaults at login", function()
    local saved = savedFrom(5)
    local uf = saved.profileData["DPS/Tank"].modules.UnitFrames
    uf.combo = { gradient = true }                  -- step 6: the old Gradient switch
    uf.playerCastbar = { attach = false }           -- step 8: a detached cast bar
    uf.targetCastbar = { width = 300 }              -- step 14: a width of the player's own
    uf.raid = { height = 40 }                       -- step 24: a tall raid tile
    local DUI = require("release_check").Load(saved)
    local get = function(k) return DUI:Get("UnitFrames", k) end
    T.eq(get("combo.colorMode"), "gradient", "the combo points keep their gradient")
    T.eq(get("playerCastbar.at"), "free", "the cast bar stays detached")
    T.eq(get("targetCastbar.fitFrame"), false, "the target's cast bar keeps its own width")
    T.eq(get("raid.healthTextPos"), "center", "a tall raid tile keeps its health text in the middle")
    T.isnil(ufError(), ufError())
end)
