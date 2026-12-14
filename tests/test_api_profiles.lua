local stub = require("stub")

-- The API's profile calls (1.30): a plugin lists the saved profiles, takes
-- them as export text, sees what two exports differ in, hears before one is
-- replaced, and adds an export back as a new profile beside the others. It
-- never replaces or deletes a saved one (test_plugins covers that refusal).
-- The game's encoder is faked with a store behind a token, as in test_profiles.

local function fakeEncoding()
    local store, n = {}, 0
    local function deep(v)
        if type(v) ~= "table" then return v end
        local o = {}
        for k, x in pairs(v) do o[k] = deep(x) end
        return o
    end
    _G.C_EncodingUtil = {
        SerializeCBOR = function(v) n = n + 1; store[n] = deep(v); return "cbor" .. n end,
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

-- A character past the setup guide, on a saved profile.
local function login()
    _G.GetNumSpecGroups = function() return 1 end
    _G.C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end }
    stub.units.player = { name = "Kaladin", isPlayer = true, class = "WARRIOR" }
    local DUI = stub.Load({ module = true, before = fakeEncoding })
    stub.RunTimers()
    DUI.DB.Active().unsaved = nil
    return DUI, DUI.API, DUI.API.For("Keeper")
end

local function keys(list)
    local out = {}
    for i, part in ipairs(list) do out[i] = part.key end
    return out
end

T.test("api profiles: the saved profiles and the one in use", function()
    local DUI, API = login()
    local P = DUI.Profiles
    P.Create("Healer")
    P.Create("alt")
    local names, active = API.Profiles()
    T.deq(names, P.Names(), "the Profiles page's order")
    T.eq(active, P.Current())
    T.truthy(#names == 3, "all three")
    names[1] = "mine now"
    T.truthy(API.Profiles()[1] ~= "mine now", "a fresh list each time")
    T.eq(API.PROFILE_NAME_MAX, P.MAX_NAME)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: nothing to list or export before login", function()
    local DUI = stub.Load({ module = true, login = false, before = fakeEncoding })
    local API = DUI.API
    local names, active = API.Profiles()
    T.deq(names, {})
    T.isnil(active)
    local text, why = API.ExportProfile()
    T.isnil(text)
    T.eq(type(why), "string", "said why")
    T.isnil((API.ProfileChanges("!DUI1_a", "!DUI1_b")))
    T.isnil(API.For("Keeper").RestoreProfile, "no call puts an export over a profile")
    T.isnil((API.For("Keeper").AddProfile("Any", "!DUI1_a")))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a profile exports as the text the Profiles page makes", function()
    local DUI, API = login()
    local P = DUI.Profiles
    DUI:Set("general", "borderPx", 3)
    DUI:Set("UnitFrames", "swing.height", 30)
    local text = API.ExportProfile()
    T.eq(string.sub(text, 1, #P.PREFIX), P.PREFIX, "marked as a profile")
    local p = P.Decode(text)
    T.eq(p.general.borderPx, 3)
    T.eq(p.modules.UnitFrames.swing.height, 30)
    -- Another profile, by name: its own settings, not the ones in use.
    P.Create("Healer")
    DUI:Set("general", "borderPx", 5)
    T.eq(P.Decode(API.ExportProfile("Healer")).general.borderPx, 3, "as it was when copied")
    T.eq(P.Decode(API.ExportProfile(P.Current())).general.borderPx, 5)
    local none, why = API.ExportProfile("Nobody")
    T.isnil(none)
    T.truthy(string.find(why, "Nobody", 1, true), "named the one it couldn't find")
    T.isnil((API.ExportProfile(42)), "a name is text")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a profile on its stand-in isn't one to export", function()
    local DUI, API = login()
    DUI.DB.Active().unsaved = true
    T.isnil((API.ExportProfile()), "nothing saved yet")
    T.deq(API.Profiles(), {})
end)

T.test("api profiles: an export whose layout can't be read keeps the earlier export's", function()
    local DUI, API = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local data = DUI.DB.Root().profileData[name]
    local export = DUI.EditMode.Export
    DUI.EditMode.Export = function() return nil end
    data.pendingLayout = "LAYOUT-ONE"
    local first = API.ExportProfile(name)
    T.eq(P.Unpack(first, P.PREFIX).layout, "LAYOUT-ONE")
    data.pendingLayout = nil
    T.isnil(P.Unpack(API.ExportProfile(name), P.PREFIX).layout, "unreadable alone: none")
    T.eq(P.Unpack(API.ExportProfile(name, first), P.PREFIX).layout, "LAYOUT-ONE", "the earlier one's")
    T.deq(keys(API.ProfileChanges(first, API.ExportProfile(name, first))), {}, "so nothing reads as changed")
    data.pendingLayout = "LAYOUT-TWO"
    T.eq(P.Unpack(API.ExportProfile(name, first), P.PREFIX).layout, "LAYOUT-TWO", "one that reads wins")
    data.pendingLayout = nil
    T.isnil(P.Unpack(API.ExportProfile(name, "not a profile"), P.PREFIX).layout, "junk for like is ignored")
    T.isnil(P.Unpack(API.ExportProfile(name, P.Encode({ v = 1 })), P.PREFIX).layout, "and so is one with no layout")
    DUI.EditMode.Export = export
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: what two exports differ in, by part", function()
    local DUI, API = login()
    local P = DUI.Profiles
    local a = API.ExportProfile()
    T.deq(API.ProfileChanges(a, API.ExportProfile()), {}, "two exports of the same settings")
    DUI:Set("general", "borderPx", 3)
    local b = API.ExportProfile()
    local list = API.ProfileChanges(a, b)
    T.deq(keys(list), { "general" })
    T.eq(list[1].label, "Appearance", "named as the import box names it")
    T.deq(keys(API.ProfileChanges(b, a)), { "general" }, "either way round")
    DUI:Set("UnitFrames", "swing.height", 30)
    DUI.DB.Positions()["unitframes.player"] = { 10, 20 }
    local c = API.ExportProfile()
    list = API.ProfileChanges(b, c)
    T.deq(keys(list), { "UnitFrames", "positions" })
    T.eq(list[1].label, DUI.L[DUI:GetModule("UnitFrames").label], "a module by its label")
    T.deq(keys(API.ProfileChanges(a, c)), { "general", "UnitFrames", "positions" }, "in the import box's order")
    local none, why = API.ProfileChanges(a, "hello")
    T.isnil(none)
    T.truthy(string.find(why, "isn't a DaylightUI profile", 1, true), "said which wasn't one")
    T.isnil((API.ProfileChanges(nil, a)))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: the screen, a window's worked-out center and an empty part aren't changes", function()
    local DUI = login()
    local P = DUI.Profiles
    local a = { v = 1, general = { borderPx = 3 }, modules = { UnitFrames = { swing = { height = 30 } }, Bags = {} },
        positions = { ["bags.bag"] = { 100, 200, at = "TOPLEFT", ax = 5, ay = 6 }, ["unitframes.player"] = { 1, 2 } },
        screen = { 1705, 1066 }, layout = "L" }
    local b = { v = 1, general = { borderPx = 3 }, modules = { UnitFrames = { swing = { height = 30 } } },
        positions = { ["bags.bag"] = { 140, 260, at = "TOPLEFT", ax = 5, ay = 6 }, ["unitframes.player"] = { 1, 2 } },
        screen = { 2560, 1440 }, full = { 3440, 1440 }, layout = "L" }
    T.deq(P.Changes(a, b), {}, "the same profile, exported with the bags another size on another screen")
    b.positions["bags.bag"].ax = 9
    T.deq(keys(P.Changes(a, b)), { "positions" }, "the point a window hangs from is its spot")
    b.positions["bags.bag"].ax = 5
    b.positions["unitframes.player"][1] = 7
    T.deq(keys(P.Changes(a, b)), { "positions" }, "any other frame counts whole")
    b.positions["unitframes.player"][1] = 1
    b.layout = nil
    T.deq(keys(P.Changes(a, b)), { "layout" }, "a layout gone is a change")
    b.layout = "L"
    b.modules.SomeoneElses = { on = true }
    local list = P.Changes(a, b)
    T.deq(keys(list), { "SomeoneElses" })
    T.eq(list[1].label, "SomeoneElses", "a module this player doesn't have, under its own name")
    T.deq(P.Changes({ v = 1 }, { v = 1, general = {}, modules = {}, positions = {} }), {}, "nothing and empty are the same")
end)

T.test("api profiles: ProfileChanging comes before each replace, while the old one still exports", function()
    local DUI, API = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local heard = {}
    API.On("ProfileChanging", function(profile, why, extra)
        local old = P.Decode(API.ExportProfile(profile))
        heard[#heard + 1] = { profile, why, old.general.borderPx }
        T.isnil(extra, "name and why, nothing more")
    end, "Keeper")
    DUI:Set("general", "borderPx", 3)
    local three = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    stub.Dismiss()
    P.ImportInto(P.Decode(three), { general = true })
    T.deq(heard[1], { name, "import", 5 }, "the import box's Into: as it was before")
    T.eq(DUI:Get("general", "borderPx"), 3)

    P.Create("Spare")
    T.truthy(P.Delete("Spare"))
    T.eq(heard[2][1], "Spare")
    T.eq(heard[2][2], "delete", "a delete, while it can still be exported")
    T.eq(heard[2][3], 3)

    P.Replace(name, P.Build(nil))
    T.eq(heard[3][2], "change", "anything else is a change")
    T.eq(#heard, 3, "and nothing more: making a profile replaces none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a reset and the setup guide say so too", function()
    local DUI, API = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local why = {}
    API.On("ProfileChanging", function(_, reason) why[#why + 1] = reason end, "Keeper")
    T.truthy(P.ResetPreset(name))
    T.eq(why[1], "reset")
    T.falsy(P.ResetPreset("Nobody"))
    T.falsy(P.Delete(name), "the one in use isn't deleted")
    T.eq(#why, 1, "a change that didn't happen isn't announced")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a listener that errors doesn't stop the change", function()
    local DUI, API = login()
    local P = DUI.Profiles
    DUI:Set("general", "borderPx", 3)
    local three = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    API.On("ProfileChanging", function() error("keeper broke") end, "Keeper")
    stub.Dismiss()
    P.ImportInto(P.Decode(three), { general = true })
    T.eq(DUI:Get("general", "borderPx"), 3, "imported all the same")
    T.eq(#stub.errors, 1, "reported once")
    T.truthy(string.find(stub.errors[1], "Keeper", 1, true), "under the plugin's name")
end)

-- What a backup plugin does: before the player's own import, delete or reset,
-- keep the profile as it was by adding it beside the others.
T.test("api profiles: a ProfileChanging listener can add a profile, and the change still goes through", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local data = DUI.DB.Root().profileData
    local made, heard = {}, 0
    API.On("ProfileChanging", function(profile, why)
        heard = heard + 1
        local text = API.ExportProfile(profile)
        made[#made + 1] = { me.AddProfile(profile .. " (" .. why .. ")", text) }
    end, "Keeper")
    DUI:Set("general", "borderPx", 3)
    local three = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    local active = DUI.DB.Active()
    stub.Dismiss()
    P.ImportInto(P.Decode(three), { general = true })
    T.eq(made[1][1], name .. " (import)", "added, under the name it was saved as")
    T.eq(data[made[1][1]].general.borderPx, 5, "holding the profile as it was before the import")
    T.eq(DUI:Get("general", "borderPx"), 3, "and the import went through")
    T.eq(DUI.DB.Active(), active, "into the profile in use, still the same table")
    T.eq(P.Current(), name, "nobody was switched to the new one")
    T.eq(heard, 1, "adding a profile doesn't itself announce a change")

    P.Create("Spare")
    data.Spare.general.borderPx = 7
    T.truthy(P.Delete("Spare"), "a delete goes through")
    T.isnil(data.Spare)
    T.eq(made[2][1], "Spare (delete)")
    T.eq(data["Spare (delete)"].general.borderPx, 7, "the deleted one kept beside the others")

    T.truthy(P.ResetPreset(name), "and a reset")
    T.eq(made[3][1], name .. " (reset)")
    T.eq(data[made[3][1]].general.borderPx, 3)
    T.eq(heard, 3)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a listener's add that's refused doesn't stop the change", function()
    local DUI, API, me = login()
    local P = DUI.Profiles
    local data = DUI.DB.Root().profileData
    local got = {}
    API.On("ProfileChanging", function(profile)
        -- Its own name is still taken while it's being deleted.
        got = { me.AddProfile(profile, API.ExportProfile(profile)) }
    end, "Keeper")
    P.Create("Spare")
    T.truthy(P.Delete("Spare"))
    T.isnil(got[1])
    T.eq(type(got[2]), "string", "said why")
    T.isnil(data.Spare, "deleted all the same")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: ProfileRenamed follows a rename that happened", function()
    local DUI, API = login()
    local P = DUI.Profiles
    P.Create("Tank")
    local heard = {}
    API.On("ProfileRenamed", function(old, new) heard[#heard + 1] = { old, new } end, "Keeper")
    T.truthy(P.Rename("Tank", "  Prot "))
    T.deq(heard[1], { "Tank", "Prot" }, "the name as it was tidied")
    T.truthy(P.Rename("Prot", "Prot"))
    T.falsy(P.Rename("Prot", ""))
    T.falsy(P.Rename("Nobody", "Somebody"))
    T.eq(#heard, 1, "the same name, a refused one and a missing profile say nothing")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a new profile from an export, beside the others", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    DUI:Set("general", "borderPx", 3)
    local text = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    local made = me.AddProfile("  Before the raid ", text)
    T.eq(made, "Before the raid", "the name it was saved under, tidied")
    T.eq(DUI.DB.Root().profileData[made].general.borderPx, 3)
    T.eq(DUI:Get("general", "borderPx"), 5, "the one in use untouched")
    T.eq(P.Current(), name, "and still the one in use")
    T.truthy(#P.Names() == 2, "listed beside the others")
    local again, why = me.AddProfile(string.rep("x", API.PROFILE_NAME_MAX + 1), text)
    T.isnil(again)
    T.eq(type(why), "string", "too long")
    T.truthy(me.AddProfile(string.rep("x", API.PROFILE_NAME_MAX), text), "the longest name allowed")
    T.isnil((me.AddProfile("", text)))
    T.isnil((me.AddProfile("   ", text)))
    T.isnil((me.AddProfile(nil, text)))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a name that differs only in capitals from a saved one is taken", function()
    local DUI, API, me = login()
    local P = DUI.Profiles
    local data = DUI.DB.Root().profileData
    P.Create("Healer")
    data.Healer.general.borderPx = 9
    local text = API.ExportProfile()
    local before = #P.Names()
    for _, clash in ipairs({ "healer", "HEALER", " hEaLeR " }) do
        local made, why = me.AddProfile(clash, text)
        T.isnil(made, clash)
        T.truthy(string.find(why, "Healer", 1, true), "names the profile it clashes with")
    end
    T.eq(data.Healer.general.borderPx, 9, "which is left as it was")
    T.isnil(data.healer)
    T.isnil(data.HEALER)
    local active = P.Current()
    T.isnil((me.AddProfile(string.upper(active), text)), "the one in use too")
    T.eq(#P.Names(), before, "nothing added")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Profiles saved by an older Daylight UI hold settings in shapes it has
-- since upgraded (DB.UPGRADES); an export of one is upgraded as it's added.
T.test("api profiles: an export from an older Daylight UI is upgraded as it's added", function()
    local DUI, API, me = login()
    local P = DUI.Profiles
    local shared = P.Snapshot(P.Current())
    shared.general = shared.general or {}
    -- Before name styles, each element's last name was a switch.
    shared.general.lastNames = { player = true, target = false }
    local text = P.Encode(shared)
    local made = me.AddProfile("From 2.0", text)
    T.eq(made, "From 2.0")
    local names = DUI.DB.Root().profileData[made].general.lastNames
    T.eq(names.player, "full", "an old switch on is the full name")
    T.eq(names.target, "first", "and off the first name")
    T.eq(names.focus, "full", "a style it didn't have takes the default")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: an export from another screen is fitted, as an import is", function()
    local DUI, API, me = login()
    stub.SetScreen(1920, 1080, 768 / 1080)
    DUI.DB.Positions()["unitframes.player"] = { -300, -200 }
    local text = API.ExportProfile()
    stub.SetScreen(2560, 1440, 768 / 1440)
    local made = me.AddProfile("Fitted", text)
    T.near(DUI.DB.Root().profileData[made].positions["unitframes.player"][1], -400, 1e-6, "as far from the middle, for the screen")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: text that isn't a profile is refused with why, and nothing changes", function()
    local DUI, API, me = login()
    local before = #DUI.Profiles.Names()
    for _, bad in ipairs({ "hello", "", "!DUI1_bxnope", false }) do
        local made, why = me.AddProfile("New", bad)
        T.isnil(made, tostring(bad))
        T.eq(type(why), "string", "said why")
    end
    T.isnil(DUI.DB.Root().profileData.New)
    T.eq(#DUI.Profiles.Names(), before)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: no profile is made in a fight", function()
    local DUI, API, me = login()
    local text = API.ExportProfile()
    stub.EnterCombat()
    T.truthy(API.ExportProfile(), "an export is only a read")
    T.deq(API.ProfileChanges(text, text), {})
    local made, why = me.AddProfile("Mid fight", text)
    T.isnil(made)
    T.eq(type(why), "string")
    T.isnil(DUI.DB.Root().profileData["Mid fight"])
    stub.LeaveCombat()
    T.eq(me.AddProfile("Mid fight", text), "Mid fight", "afterwards it goes through")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a character still on its stand-in keeps it", function()
    local DUI, API, me = login()
    local name = DUI.Profiles.Current()
    local text = API.ExportProfile()
    local active = DUI.DB.Active()
    active.unsaved = true
    local made, why = me.AddProfile(name, text)
    T.isnil(made, "the stand-in's name isn't free")
    T.eq(type(why), "string")
    T.isnil((me.AddProfile(string.lower(name), text)), "in any case")
    T.eq(DUI.DB.Active(), active, "the settings in use are still the same table")
    T.eq(DUI.DB.Root().profileData[name], active)
    T.truthy(me.AddProfile("Kept", text), "another name is fine")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
