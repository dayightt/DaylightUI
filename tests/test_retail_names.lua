-- Names on retail: the client's second name value is a realm there, never a last name.
local stub = require("stub")
local MW = require("mailworld")

local function retail(before, extra)
    local opts = { game = "retail", before = before }
    for k, v in pairs(extra or {}) do opts[k] = v end
    return stub.Load(opts)
end

T.test("retail names: the character key is Name-Realm, never Name Realm-Realm", function()
    local DUI = retail()
    T.eq(DUI.DB.CharKey(), "Tester-Stormrage")
    T.eq(DUI.DB.ShortKey(), "Tester-Stormrage")
    T.truthy(DUI.DB.Root().characters["Tester-Stormrage"], "saved under that key")
end)

T.test("retail names: your own name is one word, without the realm", function()
    local DUI = retail(function() stub.units.player = { name = "Tester", isPlayer = true, class = "PALADIN" } end)
    for _, style in ipairs({ "full", "first", "last", "initialLast", "firstInitial", "initials" }) do
        DUI:Set("general", "lastNames.player", style)
        T.eq(DUI.UnitName("player"), "Tester", style)
    end
end)

T.test("retail names: a unit from another realm shows its name with the game's mark, never the realm as a last name", function()
    local DUI = retail(function()
        stub.units.target = { name = "Jaina", realm = "Proudmoore", isPlayer = true, class = "MAGE" }
        stub.units.focus = { name = "Anduin", realm = "Area52", joinedRealm = true, isPlayer = true, class = "PRIEST" }
        stub.units.pet = { name = "Defias Pillager" }
    end)
    T.eq(DUI.UnitName("target"), "Jaina (*)")
    T.eq(DUI.UnitName("focus"), "Anduin", "a joined realm gets no mark, as in the game's own frames")
    T.eq(DUI.UnitName("pet"), "Defias Pillager", "a creature keeps its whole name")
    local first, last = DUI.FullName("target")
    T.eq(first, "Jaina"); T.eq(last, nil)
end)

T.test("retail names: a hidden name passes through untouched", function()
    local DUI = retail(function()
        stub.units.target = { name = "Jaina", realm = "Proudmoore", isPlayer = true, class = "MAGE" }
    end)
    local was = _G.UnitName
    _G.UnitName = function() return stub.Secret("Jaina"), stub.Secret("Proudmoore") end
    local ok, name = pcall(DUI.UnitName, "target")
    _G.UnitName = was
    T.truthy(ok, tostring(name))
    T.eq(stub.Plain(name), "Jaina")
end)

T.test("retail names: the setup guide greets by the name alone", function()
    local DUI = retail()
    local _, name = DUI.Installer.GreetingParts()
    T.truthy(tostring(name):find("Tester", 1, true), tostring(name))
    T.falsy(tostring(name):find("Stormrage", 1, true), tostring(name))
end)

T.test("retail names: the name style rows are hidden, and shown on Forever", function()
    local DUI = retail()
    local row = DUI.NameStyleOption("target", "on the target frame")
    T.eq(type(row.hidden) == "function" and row.hidden(), true)
    DUI = stub.Load()
    row = DUI.NameStyleOption("target", "on the target frame")
    T.falsy(row.hidden and row.hidden())
end)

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
local function settle() for _ = 1, 6 do MW.Step(); frame(4) end end
local function press(ns, label)
    for _, b in ipairs(ns.Send.page.foot.buttons) do
        if b:IsShown() and stub.Text(b.text):find(label, 1, true) then
            if not b.spec.off then b.spec.onClick(b) end
            return
        end
    end
end

T.test("retail mail: a one-word name and Name-Realm are sent, and your own name is saved as Name-Realm", function()
    retail(MW.world({ letters = {}, money = 10000 }))
    local ns = stub.mail
    T.eq(DaylightUI.DB.Character().mailName, "Tester-Stormrage")
    MW.Open(); frame(20)
    ns.Window.ShowTab("send"); frame(10)
    local page = ns.Send.page
    for i, to in ipairs({ "Beorn", "Beorn-Proudmoore" }) do
        page.to:SetText(to)
        page.subject:SetText("Hi")
        press(ns, "Send")
        settle()
        T.eq(#MW.Calls("SendMail"), i, to .. ": " .. tostring(stub.Text(page.said)))
    end
    page.to:SetText("  ")
    page.subject:SetText("Hi")
    press(ns, "Send")
    settle()
    T.eq(#MW.Calls("SendMail"), 2, "an empty name is still refused")
end)

T.test("retail mail: removing a character takes its short name too, but not a namesake on another realm", function()
    retail(MW.world({ letters = {}, money = 10000 }))
    local ns = stub.mail
    local DUI = DaylightUI
    local chars = DUI.DB.Root().characters
    local realm = DUI.DB.CharKey():match("%-(.*)$")
    local key = "Beorn-" .. realm
    chars[key] = { mailName = "Beorn-" .. realm, money = 5 }
    chars["Far-Argent Dawn"] = { mailName = "Far-ArgentDawn", mailRecent = { "Beorn", "Beorn-" .. realm } }
    for _, n in ipairs({ "Beorn-Proudmoore", "beorn", "Beorn" }) do ns.Send.Remember(n) end
    T.eq(ns.Send.AltKey("Beorn"), key, "the short name is that character")
    T.isnil(ns.Send.AltKey("Beorn-Proudmoore"))
    T.truthy(DUI.Alts.Forget(key))
    T.deq(ns.Send.Recent(), { "Beorn-Proudmoore" })
    T.deq(chars["Far-Argent Dawn"].mailRecent, { "Beorn" }, "written from another realm, it's someone else")
    _G.C_AutoComplete = { GetAutoCompleteResults = function() return { { name = "Beorn", priority = 4 }, { name = "Beornik", priority = 4 } } end }
    T.deq(ns.Send.Names("beo"), { "Beorn-Proudmoore", "Beornik" }, "the game can't suggest it back")
    _G.C_AutoComplete = nil
end)

T.test("forever names: first and last as before, and one word in To is still refused", function()
    local DUI = stub.Load({ before = function()
        stub.units.target = { name = "Jaina", lastName = "Proudmoore", isPlayer = true, class = "MAGE" }
    end })
    T.eq(DUI.UnitName("target"), "Jaina Proudmoore")
    local first, last = DUI.FullName("target")
    T.eq(first, "Jaina"); T.eq(last, "Proudmoore")
    stub.Load({ before = MW.world({ letters = {}, money = 10000 }) })
    local ns = stub.mail
    MW.Open(); frame(20)
    ns.Window.ShowTab("send"); frame(10)
    ns.Send.page.to:SetText("beorn")
    ns.Send.page.subject:SetText("Hi")
    press(ns, "Send")
    settle()
    T.eq(#MW.Calls("SendMail"), 0)
end)

T.test("retail names: /w with an accented name is left to the game, on Forever two words become the name", function()
    retail(nil, { chat = true })
    T.eq(stub.chatModule.Tell.Parse("/w Élodie Bonjour toi"), nil)
    stub.Load({ chat = true })
    T.eq(stub.chatModule.Tell.Parse("/w Élodie Bonjour toi"), "Élodie Bonjour")
end)
