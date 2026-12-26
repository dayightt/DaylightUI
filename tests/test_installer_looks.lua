local stub = require("stub")

-- The setup guide's questions that show two looks side by side
-- (InstallerLooks.lua): each starts where the setting is, picks through the
-- draft, and closing the guide puts it back.

local PW = require("panelworld")

T.test("guide: the portrait and tooltip questions pick through the draft, with both looks drawn", function()
    local DUI = stub.Load({ module = true, tooltip = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("portrait")
    T.truthy(q, "the portrait question")
    T.eq(I.Answer(q), "socket", "a new player starts on the new look")
    I.Go("q:portrait")
    T.truthy(I.pages.duel.span, "both looks drawn across the two columns")
    I.Pick(q, "classic")
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic")
    T.truthy(D.Picked("UnitFrames", "player.portraitLook"))
    q = I.QuestionById("tooltip")
    local was = I.Answer(q)
    local other = was == "rich" and "simple" or "rich"
    I.Pick(q, other)
    T.eq(DUI:Get("Tooltip", "style"), other)
    T.truthy(D.Picked("Tooltip", "style"))
    D.Revert()
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "socket", "closing the guide puts it back")
    T.eq(DUI:Get("Tooltip", "style"), was)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The Portraits question on each game: No background is one of its choices.
local function portraitsOn(game)
    local DUI = stub.Load({ game = game == "retail" and "retail" or nil, module = true })
    stub.RunTimers()
    local I = DUI.Installer
    if not I.flow then I.Show() end
    I.Start("tour")
    local function look(id) return DUI:Get("UnitFrames", id .. ".portraitLook") end
    -- What Finish would save for the setup picked.
    local function saved(role)
        local p = DUI.Profiles.ReadyData(role)
        DUI.InstallerDraft.CopyInto(p)
        return p.modules.UnitFrames
    end
    return DUI, I, look, saved
end

T.test("guide: Daylight Special starts the Portraits question on No background, your target's portrait too", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local DUI, I, look, saved = portraitsOn(game)
        I.Pick(I.QuestionById("role"), "Daylight Special")
        I.Go("q:portrait")
        local page = I.pages.duel
        T.eq(#page.choices, 3, game .. ": three choices")
        T.eq(page.choices[3].key, "bare", game)
        T.eq(page.picked, "bare", game .. ": lit")
        -- Each frame and its portrait stay inside their column.
        for _, c in ipairs(page.choices) do
            local f = page.span.frames[c.key]
            local k, _, _, _, x = f:GetScale(), f:GetPoint(1)
            local reach = page.span.reach[c.key]
            T.truthy(reach > 0, game .. ": " .. c.key .. " has a portrait past its end")
            T.near((x - reach) + x, 0, 0.01, game .. ": " .. c.key .. " centered with its portrait")
            T.truthy((f:GetWidth() + reach) * k <= DUI.InstallerDuel.AREA.w / 3 - 40, game .. ": " .. c.key .. " fits its column")
        end
        T.eq(look("target"), "bare", game .. ": the target shown as the setup has it")
        T.eq(look("party"), "classic", game .. ": and its party frames")
        -- Clicking the lit one, or trying another and coming back, is the setup as made.
        for _, keys in ipairs({ { "bare" }, { "socket", "bare" }, { "classic", "socket", "bare" } }) do
            for _, k in ipairs(keys) do I.Pick(I.QuestionById("portrait"), k) end
            local uf = saved("Daylight Special")
            T.eq(uf.player.portraitLook, "bare", game)
            T.eq(uf.target.portraitLook, "bare", game)
            T.eq(uf.party.portraitLook, "classic", game .. ": party portraits as the setup has them")
            T.eq(uf.portraits.icons, "daylightspecbare", game)
        end
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)

T.test("guide: No background on another setup takes Daylight UI's icons without circles, and leaves them with it", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local DUI, I, look, saved = portraitsOn(game)
        I.Pick(I.QuestionById("role"), "Healer")
        local q = I.QuestionById("portrait")
        local before = saved("Healer")
        I.Pick(q, "bare")
        for _, id in ipairs({ "player", "target", "party" }) do T.eq(look(id), "bare", game .. ": " .. id) end
        local uf = saved("Healer")
        T.eq(uf.portraits.icons, "daylightspecbare", game)
        T.eq(uf.portraits.npcLook, "daylightbare", game)
        I.Pick(q, "classic")
        uf = saved("Healer")
        T.eq(uf.player.portraitLook, "classic", game)
        T.eq(uf.portraits.icons, before.portraits.icons, game .. ": the setup's own icons again")
        T.eq(uf.portraits.npcLook, before.portraits.npcLook, game)
        I.Pick(q, "bare")
        DUI.InstallerDraft.Revert()
        T.eq(look("player"), "socket", game .. ": closing the guide puts it back")
        T.eq(DUI:Get("UnitFrames", "portraits.icons"), "daylightspec", game)
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)

T.test("looks: No background leaves another addon's icons alone", function()
    local DUI = stub.Load({ module = true })
    DUI:Set("UnitFrames", "portraits.icons", "fabled")
    DUI.InstallerLooks.Apply("portraitLook", "bare")
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "bare")
    T.eq(DUI:Get("UnitFrames", "portraits.icons"), "fabled")
end)

T.test("guide: the question for returning players keeps its two looks", function()
    local DUI = stub.Load({ module = true })
    local box = DUI:GetModule("UnitFrames").ns.Sample.Looks(UIParent)
    box.Refresh(340)
    T.truthy(box.frames.socket and box.frames.classic)
    T.isnil(box.frames.bare)
end)

T.test("guide: the class icons question picks through the draft", function()
    local DUI = stub.Load({ module = true, nameplates = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("plateIcons")
    T.truthy(q, "the class icons question")
    T.eq(I.Answer(q), "none", "off to start")
    I.Pick(q, "above")
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "above")
    T.truthy(D.Picked("Nameplates", "friendly.classIcon"))
    D.Revert()
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "none", "closing the guide puts it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: Make it mine asks about Proc Alerts, both drawn, picked through the draft", function()
    local DUI = stub.Load({ module = true, procs = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "MAGE", isPlayer = true } })
    end })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("procs")
    T.truthy(q, "the Proc Alerts question")
    T.eq(q.part, "Proc Alerts", "on a page of its own")
    T.eq(I.Answer(q), "on", "a new player starts with them on")
    I.Go("q:procs")
    local box = I.pages.duel.span
    T.truthy(box, "both looks drawn across the two columns")
    T.truthy(box.stages.on.flare.parts[1].tex:GetTexture() ~= nil, "a flare lit in the On look")
    T.eq(DUI:GetModule("Procs").ns.Data.BY[box.stages.on.flare.key].class, "MAGE", "one of your class's")
    I.Pick(q, "off")
    T.eq(DUI:Get("Procs", "enabled"), false)
    T.truthy(D.Picked("Procs", "enabled"))
    D.Revert()
    T.eq(DUI:Get("Procs", "enabled"), true, "closing the guide puts it back")
    I.Start("quick", "DPS/Tank")
    T.isnil(I.QuestionById("procs"), "Quick setup leaves it on without asking")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: no Proc Alerts question while the module is switched off", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local I = DUI.Installer
    if not I.flow then I.Show() end
    I.Start("tour")
    T.isnil(I.QuestionById("procs"))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("chrome: a plaque is as wide as its words and their padding, and spaced capitals skip other alphabets", function()
    local DUI = stub.Load({ module = true })
    local Chrome = DUI.InstallerChrome
    local p = Chrome.Plaque(UIParent)
    p.Set(Chrome.Spaced("First light"))
    T.eq(p:GetHeight(), 34)
    T.eq(p:GetWidth(), math.ceil(p.text:GetStringWidth()) + 2 * 44)
    T.eq(Chrome.Spaced("ab c"), "A B   C")
    T.eq(Chrome.Spaced("привет"), DUI.Style.Upper("привет"), "left alone outside the Latin alphabet")
    local t = Chrome.Title(UIParent)
    t.Set("Good evening")
    T.eq(t.ruleL:GetWidth(), 200)
    T.eq(DUI.InstallerUI.SHOW_W, 900); T.eq(DUI.InstallerUI.SHOW_H, 625)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: the spell costs question starts off and picks through the draft", function()
    local DUI = stub.Load({ module = true, actionbars = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("barCosts")
    T.truthy(q, "the spell costs question")
    T.eq(q.look, "spellCosts")
    T.eq(I.Answer(q), "off", "off by default")
    -- Its drawing: both looks, the costs only on the first.
    local box = DUI.InstallerLooks.KINDS.spellCosts.box(UIParent)
    box.Refresh(460)
    T.truthy(box.frames.on and box.frames.off, "a strip of buttons for each look")
    T.truthy(#box.frames.on.costs > 0, "costs drawn on the first")
    T.eq(#box.frames.off.costs, 0, "none on the second")
    I.Pick(q, "on")
    T.eq(DUI:Get("ActionBars", "look.costs"), true)
    T.truthy(D.Picked("ActionBars", "look.costs"))
    D.Revert()
    T.eq(DUI:Get("ActionBars", "look.costs"), false, "closing the guide puts it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: XP orbs and missing buffs are asked in Make it mine, through the draft", function()
    local DUI = stub.Load({ module = true, infopanel = true, buffs = true, before = PW.world })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    for _, spec in ipairs({ { "xpOrbs", "InfoPanel", "xpGain" }, { "buffReminder", "Buffs", "settings.reminder.enabled" } }) do
        local q = I.QuestionById(spec[1])
        T.truthy(q, "asked: " .. spec[1])
        T.eq(q.look, spec[1])
        T.eq(I.Answer(q), "on", "on by default")
        local box = DUI.InstallerLooks.KINDS[spec[1]].box(UIParent)
        box.Refresh(460)
        T.truthy(box.frames.on and box.frames.off, "a drawing for each")
        T.truthy(box.frames.on.art ~= nil, "the On one draws the preview")
        I.Pick(q, "off")
        T.eq(DUI:Get(spec[2], spec[3]), false)
        T.truthy(D.Picked(spec[2], spec[3]))
    end
    D.Revert()
    T.eq(DUI:Get("InfoPanel", "xpGain"), true, "closing the guide puts it back")
    T.eq(DUI:Get("Buffs", "settings.reminder.enabled"), true, "closing the guide puts it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: the border glow question picks through the draft", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("borderGlow")
    T.truthy(q, "the border glow question, in Make it mine")
    T.eq(I.Answer(q), "off", "off to start")
    I.Pick(q, "soft")
    T.eq(DUI:Get("general", "glow"), "soft")
    T.truthy(D.Picked("general", "glow"))
    D.Revert()
    T.eq(DUI:Get("general", "glow"), "off", "closing the guide puts it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: Make it mine asks about instant casts, Quick setup doesn't", function()
    local DUI = stub.Load({ module = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "ROGUE", isPlayer = true } })
    end })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("instantCasts")
    T.truthy(q, "the instant casts question")
    T.eq(q.part, "Frames", "with the cast bar")
    T.eq(I.Answer(q), "off", "a new player starts with it off")
    I.Pick(q, "on")
    T.eq(DUI:Get("UnitFrames", "casts.instant"), true)
    T.truthy(D.Picked("UnitFrames", "casts.instant"))
    D.Revert()
    T.eq(DUI:Get("UnitFrames", "casts.instant"), false, "closing the guide puts it back")
    I.Start("quick", "DPS/Tank")
    T.isnil(I.QuestionById("instantCasts"), "Quick setup leaves it off without asking")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("looks: the new portraits leave a frame with its portrait off alone", function()
    local DUI = stub.Load({ module = true })
    DUI:Set("UnitFrames", "focus.portrait", "none")
    DUI:Set("UnitFrames", "focus.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI.InstallerLooks.Apply("portraitLook", "socket")
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "socket")
    T.eq(DUI:Get("UnitFrames", "focus.portraitLook"), "classic")
end)

T.test("looks: a class icon already placed keeps its spot, a glow already picked its style", function()
    local DUI = stub.Load({ module = true, nameplates = true })
    DUI:Set("Nameplates", "friendly.classIcon", "before")
    DUI.InstallerLooks.Apply("plateClassIcon", "above")
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "before")
    DUI:Set("general", "glow", "neon")
    DUI.InstallerLooks.Apply("borderGlow", "soft")
    T.eq(DUI:Get("general", "glow"), "neon")
end)

T.test("looks: a new profile has NPC icons on", function()
    local DUI = stub.Load({ module = true })
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), true)
end)
