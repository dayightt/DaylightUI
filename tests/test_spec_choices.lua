-- Click-casts and a profile per spec on retail, and profile backups in both games.
local stub = require("stub")
local RW = require("retailworld")

local HOLY, PROT, RET = 65, 66, 70
local ME = "Kaladin-Stormrage"

-- The game's encoder: the same table always packs to the same text, and text that
-- was cut or changed fails to read.
local function fakeEncoding()
    local store, ids, n = {}, {}, 0
    local function deep(v)
        if type(v) ~= "table" then return v end
        local o = {}
        for k, x in pairs(v) do o[k] = deep(x) end
        return o
    end
    local function dump(v)
        if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
        local out = {}
        for k, x in pairs(v) do out[#out + 1] = dump(k) .. "=" .. dump(x) end
        table.sort(out)
        return "{" .. table.concat(out, ",") .. "}"
    end
    _G.C_EncodingUtil = {
        SerializeCBOR = function(v)
            local key = dump(v)
            if not ids[key] then n = n + 1; ids[key], store[n] = n, deep(v) end
            return "cbor" .. ids[key]
        end,
        DeserializeCBOR = function(s)
            local i = tonumber(string.match(s, "^cbor(%d+)$"))
            if not i or not store[i] then error("bad cbor") end
            return deep(store[i])
        end,
        CompressString = function(s) return "z" .. s end,
        DecompressString = function(s)
            if string.sub(s, 1, 1) ~= "z" then error("bad deflate") end
            return string.sub(s, 2)
        end,
        EncodeBase64 = function(s) return "b" .. s end,
        DecodeBase64 = function(s) return string.sub(s, 2) end,
    }
end

local SPELLS = { [2061] = "Flash Heal", [139] = "Renew", [774] = "Rejuvenation" }
local function spells()
    _G.C_Spell.GetSpellName = function(id) return SPELLS[id] end
    _G.C_Spell.GetSpellInfo = function(q)
        for id, name in pairs(SPELLS) do if q == name or q == id then return { spellID = id, name = name } end end
    end
    _G.IsPlayerSpell = function(id) return SPELLS[id] ~= nil end
end

-- A profile from before moving bars gets a question about them, which would sit in
-- front of the ones tested here.
local function noBarsQuestion(saved) if saved then saved.barFxAsked = true end end

-- A retail paladin with this saved file. spec = its number in the game's list, false
-- while the game doesn't say.
local function retail(spec, saved, class)
    local DUI, ns = stub.Load({ game = "retail", module = true, before = function()
        fakeEncoding(); spells()
        RW.Player({ class = class or "PALADIN", name = "Kaladin", realm = "Stormrage", spec = spec or nil })
        if spec == false then RW.spec = nil end
        noBarsQuestion(saved)
        DaylightUIDB = saved
    end })
    spells()
    stub.RunTimers()
    return DUI, ns, ns.ClickCast
end

-- Whether the switch to another profile is being asked.
local function asked() return stub.Asked() == "profile" end

local function reload(spec)
    stub.FireEvent("PLAYER_LOGOUT")
    return retail(spec, DaylightUIDB)
end

local function profiles(entry)
    return { version = 2, profileData = { ["DPS/Tank"] = {}, Healer = {} }, characters = { [ME] = entry } }
end

local function bind(mods, spell) return { mods = mods, button = "LeftButton", spell = spell, name = SPELLS[spell], byName = true } end

-- What a left click casts on the player's own frame, or nil.
local function casts(ns, mods)
    local f, prefix = ns.frames.player, mods ~= "" and mods .. "-" or ""
    if f:GetAttribute(prefix, "type", "1") ~= "spell" then return nil end
    return f:GetAttribute(prefix, "spell", "1")
end

-- ---------------------------------------------------------------------
-- Click-casts per spec
-- ---------------------------------------------------------------------

T.test("retail click-casts: the one old list reaches every spec, and each then goes its own way", function()
    local old = { bind("shift", 139), bind("alt", 2061) }
    local _, ns, CC = retail(1, profiles({ install = "installed", profile = "DPS/Tank", lastSpec = 1, clickCast = { old } }))
    for spec = 1, 3 do
        RW.SetSpec(spec)
        T.eq(#CC.List(), 2, "spec " .. spec .. " has both")
        T.eq(casts(ns, "shift"), "Renew")
    end
    RW.SetSpec(1)
    CC.Bind("shift", "LeftButton", 774, "Rejuvenation")
    CC.Unbind(2)
    RW.SetSpec(3)
    T.eq(#CC.List(), 2, "Retribution still has both")
    T.eq(casts(ns, "shift"), "Renew")
    T.eq(casts(ns, "alt"), "Flash Heal")
    T.truthy(CC.Rebind(1, "ctrl", "LeftButton"))
    RW.SetSpec(1)
    T.eq(#CC.List(), 1)
    T.eq(casts(ns, "shift"), "Rejuvenation"); T.isnil(casts(ns, "alt")); T.isnil(casts(ns, "ctrl"))
    local saved = DaylightUI.DB.Character().clickCast
    T.eq(#saved[1], 2, "the old list is as it was")
    T.eq(saved[1][1].spell, 139); T.eq(saved[1][1].mods, "shift")
    T.isnil(saved[PROT], "a spec nothing was changed on has no list of its own yet")
end)

T.test("retail click-casts: a list emptied on purpose stays empty, after a reload too", function()
    local _, ns, CC = retail(3, profiles({ install = "installed", clickCast = { { bind("shift", 139) } } }))
    CC.Clear()
    stub.RunTimers()
    T.eq(#CC.List(), 0); T.isnil(casts(ns, "shift"))
    RW.SetSpec(1)
    T.eq(#CC.List(), 1, "the other specs keep theirs")
    CC.Unbind(1)
    RW.SetSpec(3)
    _, ns, CC = reload(3)
    T.eq(#CC.List(), 0); T.isnil(casts(ns, "shift"))
    RW.SetSpec(1)
    T.eq(#CC.List(), 0, "emptied one by one")
    RW.SetSpec(2)
    T.eq(casts(ns, "shift"), "Renew")
end)

T.test("retail click-casts: a spec change in a fight goes on the frames after it, and an open page is told", function()
    local DUI, ns, CC = retail(1, profiles({ install = "installed" }))
    CC.Bind("shift", "LeftButton", 139, "Renew")
    stub.RunTimers()
    local told = 0
    DUI.On("ClickCastChanged", function() told = told + 1 end)
    stub.EnterCombat()
    RW.SetSpec(3)
    T.truthy(told > 0, "the page redraws, so Remove acts on the list it shows")
    T.eq(casts(ns, "shift"), "Renew", "nothing protected is written in a fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.isnil(casts(ns, "shift"), "Retribution has none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail click-casts: a login where the game doesn't say the spec yet uses the last one", function()
    local _, ns, CC = retail(1, profiles({ install = "installed" }))
    CC.Bind("shift", "LeftButton", 139, "Renew")
    RW.SetSpec(3)
    CC.Bind("shift", "LeftButton", 774, "Rejuvenation")
    _, ns, CC = reload(false)
    T.eq(casts(ns, "shift"), "Rejuvenation", "Retribution's")
    CC.Bind("alt", "LeftButton", 2061, "Flash Heal")
    RW.SetSpec(3)
    T.eq(#CC.List(), 2, "what was bound meanwhile is in its list")
end)

T.test("retail click-casts: a character with no spec yet hands its bindings to each spec", function()
    local _, ns, CC = retail(4, profiles({ install = "installed", lastSpec = 1 }))   -- one past the last: none picked
    T.isnil(DaylightUI.DB.SpecSlot())
    CC.Bind("shift", "LeftButton", 139, "Renew")
    RW.SetSpec(2)
    T.eq(casts(ns, "shift"), "Renew")
end)

T.test("forever click-casts: still one list per talent set, gone from the file when cleared", function()
    local active = 1
    local DUI, ns = stub.Load({ module = true, before = function()
        spells()
        _G.GetNumSpecGroups = function() return 2 end
        _G.C_SpecializationInfo = { GetActiveSpecGroup = function() return active end }
        DaylightUIDB = nil
    end })
    spells()
    local CC = ns.ClickCast
    CC.Bind("shift", "LeftButton", 139, "Renew")
    active = 2
    stub.FireEvent("ACTIVE_TALENT_GROUP_CHANGED", 2, 1); stub.RunTimers()
    T.eq(DUI.DB.SpecSlot(), 2); T.eq(#DUI.DB.Specs(), 0)
    T.eq(#CC.List(), 0, "the second set starts with nothing, not a copy")
    active = 1
    stub.FireEvent("ACTIVE_TALENT_GROUP_CHANGED", 1, 2); stub.RunTimers()
    CC.Clear()
    T.isnil(DUI.DB.Character().clickCast[1])
end)

-- ---------------------------------------------------------------------
-- A profile per spec
-- ---------------------------------------------------------------------

T.test("retail profiles: an existing character stays on its profile in every spec, never asked", function()
    local DUI = retail(3, profiles({ install = "installed", profile = "Healer", lastSpec = 1 }))
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    for spec = 1, 3 do
        RW.SetSpec(spec)
        T.eq(DUI.DB.Pick(), "Healer")
        T.falsy(asked(), "spec " .. spec)
    end
    T.eq(DUI.DB.ActiveName(), "Healer")
    T.isnil(DUI.DB.Character().specProfiles)
    T.eq(DUI.Profiles.CurrentSlot(), "character", "an import still goes to every spec")
end)

T.test("retail profiles: a spec's own profile is offered on the swap, and picked at the next login", function()
    local DUI = retail(3, profiles({ install = "installed", profile = "DPS/Tank" }))
    DUI.Profiles.Choose(HOLY, "Healer")
    T.falsy(asked(), "Retribution isn't touched")
    RW.SetSpec(1)
    T.truthy(asked())
    T.truthy(string.find(stub.AskText(), "Healer", 1, true)); T.truthy(string.find(stub.AskText(), "spec", 1, true), stub.AskText())
    -- Straight back: the question about the other profile goes.
    RW.SetSpec(3)
    T.falsy(asked())
    RW.SetSpec(1)
    stub.Dismiss()   -- Later
    DUI = reload(1)
    T.eq(DUI.DB.ActiveName(), "Healer")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true); stub.RunTimers()
    T.falsy(asked())
    -- The game doesn't say the spec at login: the last one played.
    DUI = reload(false)
    T.eq(DUI.DB.ActiveName(), "Healer")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true); stub.RunTimers()
    T.falsy(asked())
    DUI = reload(3)
    T.eq(DUI.DB.ActiveName(), "DPS/Tank", "Retribution follows the character's")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail profiles: a spec event while still loading in asks nothing and saves nothing", function()
    local DUI = retail(3, profiles({ install = "installed", profile = "DPS/Tank", specProfiles = { [HOLY] = "Healer" } }))
    local DB = DUI.DB
    DB.loggedIn, DB.specKnown = nil, nil
    RW.SetSpec(1)
    T.falsy(asked())
    T.eq(DB.Character().lastSpec, RET)
    DB.loggedIn, DB.specKnown = true, true
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    T.truthy(asked(), "once in the world it is")
end)

T.test("retail profiles: once a spec has its own, an import goes to it, and rename and delete follow it", function()
    local DUI = retail(3, profiles({ install = "installed", profile = "DPS/Tank" }))
    local P = DUI.Profiles
    P.Assign(RET, "Healer")
    T.eq(P.CurrentSlot(), RET)
    T.eq(P.Chosen(RET), "Healer"); T.eq(P.Chosen(HOLY), "DPS/Tank")
    T.deq(P.UsersOf("Healer"), { ME })
    T.truthy(P.Rename("Healer", "Heals"))
    T.eq(P.Chosen(RET), "Heals")
    T.truthy(P.Delete("Heals"))
    T.eq(P.Chosen(RET), "DPS/Tank"); T.eq(P.CurrentSlot(), "character")
    P.Assign(RET, "DPS/Tank"); P.Assign(RET, P.NONE)
    T.eq(P.CurrentSlot(), "character", "back to following the character's")
end)

-- Needs Installer.Slots to use Profiles.CurrentSlot.
T.test("retail profiles: the setup guide sets up the spec in use when that spec has its own profile", function()
    local DUI = retail(3, profiles({ install = "installed", profile = "DPS/Tank" }))
    T.deq(DUI.Installer.Slots(), { "character" })
    DUI.Profiles.Assign(RET, "Healer")
    T.deq(DUI.Installer.Slots(), { RET })
end)

local function characterRows(DUI)
    local shown = {}
    for _, g in ipairs(DUI.Options.GetPage("profiles").groups) do
        if g.label == "This character" then
            for _, it in ipairs(g.items) do
                if it.type == "dropdown" and not (it.hidden and it.hidden()) then shown[#shown + 1] = it end
            end
        end
    end
    return shown
end

T.test("retail profiles: a row per spec, named in its color, starting on the character's profile", function()
    local DUI = retail(3, profiles({ install = "installed", profile = "DPS/Tank" }))
    local rows = characterRows(DUI)
    T.eq(#rows, 5, "Profile, three specs, Controller mode")
    T.eq(rows[1].label, "Profile"); T.eq(rows[5].label, "Controller mode")
    local hex = DUI.Win.Parts.Hex
    T.eq(rows[2].label, hex(DUI.Style.SpecColor(HOLY)) .. "Holy|r")
    T.eq(rows[4].label, hex(DUI.Style.SpecColor(RET)) .. "Retribution|r")
    local values, keys = rows[2].choices()
    T.eq(rows[2].get(), keys[1]); T.eq(values[keys[1]], "Same as Profile")
    rows[2].set("Healer")
    T.eq(rows[2].get(), "Healer"); T.eq(rows[3].get(), keys[1])
    T.eq(DUI.DB.Character().specProfiles[HOLY], "Healer")
    rows[2].set(keys[1])
    T.isnil(DUI.DB.Character().specProfiles[HOLY])
    DUI = retail(1, profiles({ install = "installed" }), "DRUID")
    T.eq(#characterRows(DUI), 6, "a druid has four")
end)

T.test("forever profiles: the page's rows are the ones it had", function()
    local DUI = stub.Load({ before = function()
        _G.GetNumSpecGroups = function() return 2 end
        _G.C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end }
        DaylightUIDB = nil
    end })
    local rows = characterRows(DUI)
    T.eq(#rows, 3)
    T.eq(rows[1].label, "Primary talents"); T.eq(rows[2].label, "Secondary talents"); T.eq(rows[3].label, "Controller mode")
    T.eq(DUI.Profiles.CurrentSlot(), 1)
end)

-- ---------------------------------------------------------------------
-- Backups
-- ---------------------------------------------------------------------

local function forever(saved)
    local DUI = stub.Load({ module = true, before = function()
        fakeEncoding()
        _G.GetNumSpecGroups = function() return 1 end
        _G.C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end }
        stub.units.player = { name = "Kaladin", isPlayer = true, class = "WARRIOR" }
        noBarsQuestion(saved)
        DaylightUIDB = saved
    end })
    stub.RunTimers()
    return DUI, DUI.Profiles
end
local function two() return { version = 2, profileData = { ["DPS/Tank"] = {}, Healer = {} } } end

T.test("backups: an existing player's file gets nothing until there's a backup", function()
    local _, P = forever(two())
    T.eq(#P.Backups(), 0)
    stub.FireEvent("PLAYER_LOGOUT")
    T.isnil(DaylightUIDB.profileBackups)
end)

T.test("backups: a deleted profile comes back whole, what sharing leaves out too", function()
    local saved = two()
    saved.profileData.Healer = { general = { borderPx = 3 }, positions = { ["unitframes.player"] = { 10, 20 } },
        modules = { UnitFrames = { swing = { height = 44 } }, Buffs = { history = { [1459] = "Arcane Intellect" } },
                    Bags = { position = { 100, 200 } } } }
    local _, P = forever(saved)
    T.truthy(P.Delete("Healer"))
    T.isnil(DaylightUIDB.profileData.Healer)
    local b = P.Backups()[1]
    T.eq(b.profile, "Healer"); T.eq(b.auto, "deleted"); T.eq(type(b.text), "string", "packed small")
    -- Over a logout, as saved data.
    stub.FireEvent("PLAYER_LOGOUT")
    T.eq(P.RestoreBackup(DaylightUIDB.profileBackups[1]), "Healer")
    local p = DaylightUIDB.profileData.Healer
    T.eq(p.general.borderPx, 3); T.eq(p.modules.UnitFrames.swing.height, 36,
        "never opened since an old version, so it took the step that switching to it would")
    T.eq(p.positions["unitframes.player"][2], 20)
    T.eq(p.modules.Buffs.history[1459], "Arcane Intellect", "learned as you play")
    T.deq(p.modules.Bags.position, { 100, 200 }, "a window's spot")
    T.eq(#P.Backups(), 1, "nothing was overwritten, so nothing more was backed up")
end)

T.test("backups: a profile in use comes back exactly, no upgrade step taken twice", function()
    local saved = two()
    saved.profileData["DPS/Tank"] = { modules = { UnitFrames = { swing = { height = 44 } } } }
    local DUI, P = forever(saved)
    T.eq(DUI:Get("UnitFrames", "swing.height"), 36, "its old step, at load")
    local b = P.Backup()
    DUI:Set("UnitFrames", "swing.height", 60)
    T.eq(P.RestoreBackup(b), "DPS/Tank")
    T.eq(DUI:Get("UnitFrames", "swing.height"), 36)
end)

T.test("backups: an import into the profile in use can be taken back, layout and all, in a fight too", function()
    local DUI, P = forever(two())
    DUI:Set("general", "borderPx", 5)
    local layout = "mine"
    local E = DUI.EditMode
    E.Exists = function() return true end
    E.Export = function() return layout end
    E.Replace = function(text) layout = text; return true end
    P.ImportInto({ v = 1, general = { borderPx = 3 }, modules = {}, positions = {}, layout = "theirs" },
        { general = true, [P.LAYOUT] = true })
    stub.Dismiss()
    T.eq(DUI:Get("general", "borderPx"), 3); T.eq(layout, "theirs")
    local b = P.Backups()[1]
    T.eq(b.auto, "replaced")
    stub.EnterCombat()
    T.eq(P.RestoreBackup(b), "DPS/Tank")
    T.eq(DUI:Get("general", "borderPx"), 5, "the live settings are the restored ones")
    T.eq(layout, "theirs", "Edit Mode waits for the end of the fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(layout, "mine")
    T.eq(stub.Asked(), "profileReload")
    T.eq(#P.Backups(), 2, "what the import had made is backed up in turn")
    DUI:Set("general", "borderPx", 6)
    T.eq(DaylightUIDB.profileData["DPS/Tank"].general.borderPx, 6, "a change made before the reload isn't lost")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("backups: a reset is backed up first", function()
    local DUI, P = forever(two())
    DUI:Set("general", "borderPx", 5)
    T.truthy(P.ResetPreset("DPS/Tank"))
    stub.Dismiss()
    T.eq(#P.Backups(), 1)
    P.RestoreBackup(P.Backups()[1])
    T.eq(DUI:Get("general", "borderPx"), 5)
end)

T.test("backups: the last ten automatic ones are kept, those made by hand never go", function()
    local DUI, P = forever(two())
    local mine = P.Backup()
    for i = 1, 14 do
        DUI:Set("general", "shadowPx", i)
        P.Backup(nil, "replaced")
    end
    local list, auto = P.Backups(), 0
    for _, b in ipairs(list) do if b.auto then auto = auto + 1 end end
    T.eq(auto, P.AUTO_BACKUPS); T.eq(#list, auto + 1)
    T.eq(list[1], mine)
    local oldest = P.Unpack(list[2].text, P.BACKUP_PREFIX).profile.general.shadowPx
    T.eq(oldest or DUI.DB.GENERAL_DEFAULTS.shadowPx, 5, "the oldest go first")
    P.Backup(nil, "replaced")
    T.eq(#P.Backups(), auto + 1, "nothing changed since the last: no second copy")
    T.truthy(P.Unpack(P.Backups()[2].text, P.BACKUP_PREFIX).profile.general.shadowPx == oldest, "and none dropped for it")
end)

T.test("backups: the setup guide's previews aren't in one", function()
    local DUI, P = forever(two())
    DUI:Set("general", "borderPx", 5)
    local D = DUI.InstallerDraft
    D.Begin()
    D.Set("general", "borderPx", 2)
    local b = P.Backup()
    T.eq(P.Unpack(b.text, P.BACKUP_PREFIX).profile.general.borderPx, 5)
    T.eq(DUI:Get("general", "borderPx"), 2, "the preview itself stays on screen")
    D.Revert()
end)

T.test("backups: one from an older version takes the steps an old profile takes at load", function()
    local _, P = forever(two())
    local old = { profile = "Old", at = time(), data = { profile = { general = {}, modules = {}, positions = {} } } }
    T.eq(P.RestoreBackup(old), "Old")
    T.eq(DaylightUIDB.profileData.Old.modules.InfoPanel.xp.hideEmpty, false, "looks the way it did then")
    T.isnil(next(old.data.profile.modules), "the backup itself isn't changed")
end)

T.test("backups: kept as a plain table when the client can't pack; a damaged one is refused", function()
    local _, P = forever(two())
    _G.C_EncodingUtil = nil
    DaylightUIDB.profileData.Healer.general = { borderPx = 3 }
    P.Delete("Healer")
    local b = P.Backups()[1]
    T.isnil(b.text); T.truthy(b.data)
    T.eq(P.RestoreBackup(b), "Healer")
    T.eq(DaylightUIDB.profileData.Healer.general.borderPx, 3)
    fakeEncoding()
    local ok, why = P.RestoreBackup({ profile = "Healer", at = time(), text = P.BACKUP_PREFIX .. "bzcut" })
    T.isnil(ok); T.truthy(string.find(why, "damaged", 1, true))
    T.eq(DaylightUIDB.profileData.Healer.general.borderPx, 3, "and the profile is left alone")
end)

T.test("backups: the page's button makes one, Restore asks first, Delete takes two clicks", function()
    local DUI, P = forever(two())
    local card
    for _, g in ipairs(DUI.Options.GetPage("profiles").groups) do if g.label == "Backups" then card = g end end
    local make, list = card.items[1], card.items[2]
    T.falsy(make.disabled())
    DUI:Set("general", "borderPx", 5)
    make.func()
    DUI:Set("general", "borderPx", 3)
    T.eq(#P.Backups(), 1); T.isnil(P.Backups()[1].auto)
    local row = CreateFrame("Frame", nil, UIParent)
    list.build(row); list.update(row)
    local line = row.lines[1]
    T.eq(line.label:GetText(), "DPS/Tank"); T.falsy(row.empty:IsShown())
    line.other:Click()
    T.eq(stub.Asked(), "profileRestore"); T.truthy(string.find(stub.AskText(), "DPS/Tank", 1, true))
    T.eq(DUI:Get("general", "borderPx"), 3, "nothing yet")
    stub.Answer(true)
    T.eq(DUI:Get("general", "borderPx"), 5)
    stub.Dismiss()
    T.eq(#P.Backups(), 2)
    list.update(row)
    T.truthy(string.find(row.lines[1].tag:GetText(), "overwritten", 1, true), "newest first: " .. row.lines[1].tag:GetText())
    row.lines[1].delete:Click()
    T.eq(#P.Backups(), 2, "one click only arms it")
    stub.Advance(1)
    row.lines[1].delete:Click()
    T.eq(#P.Backups(), 1); T.isnil(P.Backups()[1].auto, "the one made by hand is left")
    list.update(row)
    T.falsy(row.lines[2]:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
