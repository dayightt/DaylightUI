-- The first half of tools/snap.py. It opens a Daylight UI window in the fake game,
-- lets every fade and glide finish, and writes what's on screen (each shown frame,
-- texture and text: anchors, size, scale, alpha, colors, texture files, text and
-- font) to tests/snaps/<name>.json. snap.py lays it out the way the client does
-- and draws it. Run snap.py, not this.
--   luajit tools/snap.lua <recipe> [arg]       a recipe below
--   luajit tools/snap.lua --file my.lua [arg]  your own: the file returns
--       { before = fn() (optional, before load), open = fn(DUI, arg) -> frame to crop to (optional),
--         play = fn(DUI, arg) (optional: something to do once it's open, for --gif) }
-- With SNAP_GIF=<folder> (snap.py --gif) it instead writes every step of the
-- opening (and of play) as <folder>/0001.json..., and snap.py draws each into a GIF.

package.path = "tests/?.lua;" .. package.path
T = T or {}   -- tests/stub.lua reads the test helpers' table
local stub = require("stub")

local ALL = { module = true, actionbars = true, buffs = true, skins = true, bags = true, nameplates = true,
              tooltip = true, procs = true, qol = true, chat = true, infopanel = true, quests = true, auctionhouse = true }

-- The border glow recipes' screen: a two-color accent on the borders, 2 px.
local function glowSetUp(DUI, style, arg)
    DUI:Set("general", "accent", "customGradient")
    DUI:Set("general", "accentGradient.count", 2)
    DUI:Set("general", "accentGradient.c1", { 0.184, 0.420, 1.000 })
    DUI:Set("general", "accentGradient.c2", { 1.000, 0.227, 0.549 })
    if arg ~= "border" then DUI:Set("general", "borderColor", "accent") end
    DUI:Set("general", "borderPx", 2)
    DUI:Set("general", "heavyBorder", false)
    DUI:Set("general", "glow", style)
    DUI:Set("general", "glowPx", DUI.ShellGlow.PRESETS[style].px)
    DUI:Set("general", "glowAlpha", DUI.ShellGlow.PRESETS[style].a)
    -- The look repaints once a frame out of a fight: let it before the pull.
    stub.RunTimers()
    stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                          class = "WARRIOR", power = 40, maxPower = 100 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.EnterCombat()
end

-- Each recipe: before (the test world, optional), open(DUI, arg) -> the frame to crop to (nil = the whole screen).
-- For --gif, optional film = { open = s, play = s }: how long each part is filmed (1.2 s each by default).
local RECIPES = {
    readycheck = { about = "the game's ready check in the window look [raid: a difficulty line too]", before = function()
        local f = CreateFrame("Frame", "ReadyCheckFrame", UIParent)
        f:SetSize(323, 112); f:SetPoint("CENTER", UIParent, "CENTER", 0, -10); f:SetFrameStrata("DIALOG"); f:Hide()
        local l = CreateFrame("Frame", "ReadyCheckListenerFrame", f)
        l:SetAllPoints(f); l:Hide()
        l.Text = l:CreateFontString("ReadyCheckFrameText", "ARTWORK")
        l.TitleContainer = CreateFrame("Frame", nil, l)
        l.TitleContainer.TitleText = l.TitleContainer:CreateFontString(nil, "OVERLAY")
        l.TitleContainer.TitleText:SetText("Ready Check")
        l.PortraitContainer = CreateFrame("Frame", nil, l)
        l.PortraitContainer:SetSize(1, 1); l.PortraitContainer:SetPoint("TOPLEFT", l, "TOPLEFT", 0, 0)
        l.PortraitContainer.Portrait = l.PortraitContainer:CreateTexture("ReadyCheckPortrait", "BACKGROUND")
        l.PortraitContainer.Portrait:SetTexture(134400)
        for key, words in pairs({ Yes = "Ready", No = "Not Ready" }) do
            local b = CreateFrame("Button", "ReadyCheckFrame" .. key .. "Button", l)
            local fs = b:CreateFontString(nil, "ARTWORK")
            fs:SetPoint("CENTER", b, "CENTER", 0, 0)
            fs:SetText(words)
            function b:GetFontString() return fs end
            l[key .. "Button"] = b
        end
    end, open = function(_, arg)
        local l = ReadyCheckListenerFrame
        l.Text:SetText("Kaladan Lightsdawn has initiated a ready check."
            .. (arg == "raid" and "\nRaid Difficulty: Normal" or ""))
        ReadyCheckFrame:Show(); l:Show()
        stub.FireEvent("READY_CHECK", "Kaladan Lightsdawn", 30)
        stub.RunTimers()
        return ReadyCheckFrame
    end },
    ui = { about = "the screen after login: unit frames, bars, panel, chat", open = function() end },
    bossframes = { about = "retail: test mode's boss and arena frames [below|above|slide|free: where their cast bars sit] [auras]",
      game = "retail", world = "retailworld", without = { "actionbars", "bags", "quests", "auctionhouse" },
      before = function(RW) RW.Player({ class = "MAGE" }) end,
      open = function(DUI, arg)
        local ns = DUI:GetModule("UnitFrames").ns
        arg = arg or ""
        for _, k in ipairs({ "boss", "arena" }) do
            local at = arg:match("below") or arg:match("above") or arg:match("slide") or arg:match("free")
            if at then DUI:Set("UnitFrames", k .. "Castbar.at", at) end
            if arg:find("auras") then DUI:Set("UnitFrames", k .. "Auras.debuffs", true); DUI:Set("UnitFrames", k .. "Auras.buffs", true) end
        end
        stub.RunTimers()
        DUI.SetTestMode(true)
        stub.UnitWatch()
        stub.RunTimers()
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", ns.Boss.holder, "TOPLEFT", -190, 50)
        box:SetPoint("BOTTOMRIGHT", ns.Arena.holder, "BOTTOMRIGHT", 110, -40)
        return box
      end },
    tileinfo = { about = "retail: big defensive, lost max health and other phase on raid tiles [party: on the party's]",
      game = "retail", world = "retailworld", without = { "actionbars", "bags", "quests", "auctionhouse" },
      before = function(RW) RW.Player({ class = "MAGE" }) end,
      open = function(DUI, arg)
        local ns = DUI:GetModule("UnitFrames").ns
        ns.Raid.SetEditing(20)
        DUI.SetTestSolo({ arg == "party" and "party" or "raid" })
        stub.RunTimers()
        local at = arg == "party" and ns.Party.holder or ns.Raid.holder
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", at, "TOPLEFT", -40, 40)
        box:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT", 40, -40)
        return box
      end },
    healermana = { about = "retail: the healer mana list, test mode's three healers [up: growing up]",
      game = "retail", world = "retailworld", without = { "actionbars", "bags", "quests", "auctionhouse" },
      before = function(RW) RW.Player({ class = "MAGE" }) end,
      open = function(DUI, arg)
        local ns = DUI:GetModule("UnitFrames").ns
        if arg == "up" then DUI:Set("UnitFrames", "healerMana.growUp", true); stub.RunTimers() end
        DUI.SetTestSolo({ "healermana" })
        stub.RunTimers()
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", ns.HealerMana.holder, "TOPLEFT", -15, 15)
        box:SetPoint("BOTTOMRIGHT", ns.HealerMana.holder, "BOTTOMRIGHT", 15, -15)
        return box
      end },
    platecues = { about = "retail: nameplate cues: important cast, cast at you, focus, not pulled, refresh light",
      game = "retail", world = "retailworld", without = { "unitframes", "actionbars", "bags", "quests", "auctionhouse" },
      before = function(RW) RW.Player({ class = "PRIEST" }) end,
      open = function(DUI)
        local ns = DUI:GetModule("Nameplates").ns
        local S = ns.Sample
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetSize(560, 420); box:SetPoint("CENTER")
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.14, 0.15, 0.17, 1)
        for i, v in ipairs({ { "cast", "cueView", "important" }, { "cast", "cueView", "you" }, { "target", "markView", "focus" },
                             { "target", "markView", "idle" }, { "auras" } }) do
            if v[2] then S[v[2]] = v[3] end
            local s = S.New(v[1], box)
            s.Refresh(270, 135)
            s.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 5 + ((i - 1) % 2) * 280, -5 - math.floor((i - 1) / 2) * 138)
        end
        return box
      end },
    bosstimeline = { about = "retail: the boss timeline with a warning under it [vertical] [page|pagevertical: its options page]",
      game = "retail", world = "retailworld", without = { "unitframes", "actionbars", "bags", "quests", "auctionhouse", "nameplates" },
      before = function(RW) RW.Player({ class = "PRIEST" }); require("bossworld").Install() end,
      open = function(DUI, arg)
        local BT, up = DUI.BossTimeline, arg == "vertical"
        if arg == "page" or arg == "pagevertical" then
            if arg == "pagevertical" then DUI:Set("general", "bossTimeline.dir", "vertical") end
            DUI.OptionsPanel.Show("bosstimeline")
            return _G.DaylightUIOptions
        end
        if up then DUI:Set("general", "bossTimeline.dir", "vertical") end
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetSize(up and 700 or 660, up and 660 or 200); box:SetPoint("CENTER")
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.14, 0.15, 0.17, 1)
        local v = BT.New(box)
        v.frame:SetPoint(up and "LEFT" or "TOP", box, up and "LEFT" or "TOP", up and 130 or 0, up and 0 or -60)
        v:Samples(true)
        for _, e in pairs(v.entries) do DUI.Motion.AlphaTo(e.over, 1, 0); DUI.Motion.AlphaTo(e.name, e.wantName and 1 or 0, 0); DUI.Motion.AlphaTo(e.glow, e.hot and 1 or 0, 0) end
        local lift = CreateFrame("Frame", nil, box); lift:SetFrameLevel(box:GetFrameLevel() + 6)
        local p = DUI.BossWarnings.NewPanel(lift)
        DUI.BossWarnings.Dress(p); DUI.BossWarnings.Fill(p, DUI.BossWarnings.SAMPLE)
        p.line:SetWidth(p.room * 0.7)
        p:SetPoint(up and "RIGHT" or "BOTTOM", box, up and "RIGHT" or "BOTTOM", up and -20 or 0, up and 0 or 16)
        return box
      end },
    raidpets = { about = "test mode's raid of 20 with the pets on [left|free: that spot] [wide: pets 20 px wider, 6 shorter]", open = function(DUI, arg)
        local ns = DUI:GetModule("UnitFrames").ns
        DUI:Set("UnitFrames", "raid.pets.show", true)
        if arg == "left" or arg == "free" then DUI:Set("UnitFrames", "raid.pets.at", arg) end
        if arg == "wide" then
            DUI:Set("UnitFrames", "raid.pets.extraWidth", 20)
            DUI:Set("UnitFrames", "raid.pets.extraHeight", -6)
        end
        stub.RunTimers()
        ns.Raid.SetEditing(20)
        DUI.SetTestSolo({ "raid" })
        stub.RunTimers()
        -- Cropped to the raid and its pets together.
        local box = CreateFrame("Frame", nil, UIParent)
        local raid, pets = ns.Raid.holder, ns.RaidPets.holder
        local first, last = raid, pets
        if arg == "left" then first, last = pets, raid end
        box:SetPoint("TOPLEFT", first, "TOPLEFT", -20, 20)
        box:SetPoint("RIGHT", last, "RIGHT", 20, 0)
        box:SetPoint("BOTTOM", raid, "BOTTOM", 0, -20)
        if arg == "free" then return nil end
        return box
    end },
    skyriding = { about = "retail: the skyriding charges row, mounted [n: charges of 6, default 4]",
      game = "retail", world = "retailworld", without = { "actionbars", "bags", "quests", "auctionhouse" },
      before = function(RW, arg)
        stub.units = stub.units or {}
        stub.units.player = { name = "Tester", class = "WARRIOR", isPlayer = true, level = 80, health = 820, maxHealth = 1000,
            power = 60, maxPower = 100, powerType = 1, powerToken = "RAGE", reaction = 5 }
        RW.Player({ class = "WARRIOR", spec = 1 })
        RW.Resources()
        require("skyworld").Install({ charges = tonumber(arg) or 4, start = GetTime() - 6, mounted = true, flying = true })
      end,
      open = function(DUI)
        local ns = DUI:GetModule("UnitFrames").ns
        stub.FireEvent("PLAYER_ENTERING_WORLD")
        stub.RunTimers()
        local r = ns.Resources.rows.skyriding
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", r.holder, "TOPLEFT", -40, 30)
        box:SetPoint("BOTTOMRIGHT", r.holder, "BOTTOMRIGHT", 40, -30)
        return box
    end },
    retailresources = { about = "retail: a class's resource rows by the player frame [CLASS,spec,below|free|personal|gradient|test]",
      game = "retail", world = "retailworld", without = { "actionbars", "bags", "quests", "auctionhouse" },
      before = function(RW, arg)
        local class, spec = (arg or ""):match("^(%u*),?(%d*)")
        class = class ~= "" and class or "PALADIN"
        local P = RW.POWER
        stub.units = stub.units or {}
        stub.units.player = { name = "Tester", class = class, isPlayer = true, level = 80, health = 820, maxHealth = 1000,
            power = 60, maxPower = 100, mana = 600, maxMana = 1000, powerType = class == "ROGUE" and 3 or 0,
            powerToken = class == "ROGUE" and "ENERGY" or "MANA", reaction = 5 }
        RW.Player({ class = class, spec = tonumber(spec) or 3 })
        local runes = {}
        for i = 1, 6 do runes[i] = { ready = i ~= 2 and i ~= 5, start = GetTime() - i, duration = 10 } end
        RW.Resources({ powers = { [P.HolyPower] = 3, [P.ComboPoints] = 4, [P.SoulShards] = 27, [P.Chi] = 2, [P.ArcaneCharges] = 3,
                                  [P.Essence] = 3 },
            maxPowers = { [P.HolyPower] = 5, [P.ComboPoints] = 7, [P.SoulShards] = 5, [P.Chi] = 5, [P.ArcaneCharges] = 4,
                          [P.Essence] = 5 },
            powerMods = { [P.SoulShards] = 10 }, runes = runes, stagger = 420 })
      end,
      open = function(DUI, arg)
        local how = (arg or ""):match(",%d*,?(%a*)$") or ""
        local ns = DUI:GetModule("UnitFrames").ns
        for _, r in ipairs(ns.Resources.order) do
            local key = "resources." .. r.id .. "."
            if how == "below" then DUI:Set("UnitFrames", key .. "side", "below") end
            if how == "free" then DUI:Set("UnitFrames", key .. "anchor", "free") end
            if how == "gradient" then DUI:Set("UnitFrames", key .. "colorMode", "gradient") end
            if how == "personal" then
                DUI:Set("UnitFrames", "personal.enabled", true)
                DUI:Set("UnitFrames", key .. "anchor", "personal")
            end
        end
        stub.RunTimers()
        if how == "test" then DUI.SetTestMode(true); stub.RunTimers() end
        local f = ns.frames.player
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", f, "TOPLEFT", -90, 70)
        box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 60, -80)
        return box
    end },
    personal = { about = "the personal display, big, on a druid in cat form with its mana strip [caster: in caster form]", open = function(DUI, arg)
        local ns = DUI:GetModule("UnitFrames").ns
        local u = stub.units.player
        u.class, u.mana, u.maxMana = "DRUID", 640, 1000
        if arg == "caster" then u.powerToken, u.power, u.maxPower = "MANA", 640, 1000
        else u.powerToken, u.power, u.maxPower = "ENERGY", 70, 100 end
        DUI:Set("UnitFrames", "personal.enabled", true)
        DUI:Set("UnitFrames", "personal.follow", "fixed")
        DUI:Set("UnitFrames", "personal.width", 300)
        DUI:Set("UnitFrames", "personal.height", 20)
        DUI:Set("UnitFrames", "personal.powerHeight", 10)
        stub.RunTimers()
        stub.EnterCombat()
        stub.FireEvent("UNIT_DISPLAYPOWER", "player")
        stub.RunTimers()
        local box = CreateFrame("Frame", nil, UIParent)
        local h = ns.Personal.frame
        box:SetPoint("TOPLEFT", h, "TOPLEFT", -20, 20)
        box:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 20, -30)
        return box
    end },
    fight = { about = "in a fight with a target: everything awake [thin|thick: that portrait ring, no middle line]", open = function(DUI, ring)
        if ring == "thin" or ring == "thick" then
            DUI:Set("UnitFrames", "portraits.ringWidth", ring)
            DUI:Set("UnitFrames", "portraits.ringLine", false)
        end
        stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                              class = "WARRIOR", power = 40, maxPower = 100 }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.EnterCombat()
    end },
    ends = { about = "player and target in a fight with a heal and a shield, each end picked: [left,right] each straight|slash|backslash (default slash,backslash), [raid] for raid tiles", open = function(DUI, arg)
        local l, r, what = string.match(arg or "", "^(%a*),?(%a*),?(%a*)$")
        l = (l ~= "" and l) or "slash"
        r = (r ~= "" and r) or "backslash"
        local S = DUI.Style
        -- The player's inner end is its right, the target's its left.
        local function ends(frame, inner)
            local lOn, lFlip = S.EndFromGlyph("left", l)
            local rOn, rFlip = S.EndFromGlyph("right", r)
            local innerOn, innerFlip = rOn, rFlip
            local outerOn, outerFlip = lOn, lFlip
            if inner == "left" then innerOn, innerFlip, outerOn, outerFlip = lOn, lFlip, rOn, rFlip end
            DUI:Set("UnitFrames", frame .. ".portrait", "none")
            DUI:Set("UnitFrames", frame .. ".slant", innerOn)
            DUI:Set("UnitFrames", frame .. ".slantUnder", innerFlip)
            DUI:Set("UnitFrames", frame .. ".slantOuter", outerOn)
            DUI:Set("UnitFrames", frame .. ".slantUnderOuter", outerFlip)
        end
        ends("player", "right")
        ends("target", "left")
        if what == "raid" then
            ends("raid", "right")
            DUI.SetTestMode(true)
            return
        end
        stub.units.player.health, stub.units.player.maxHealth = 540, 1000
        stub.units.player.incoming, stub.units.player.absorbs = 150, 120
        stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                              class = "WARRIOR", power = 40, maxPower = 100, incoming = 100, absorbs = 80 }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.EnterCombat()
        stub.FireEvent("UNIT_HEALTH", "player")
        stub.units.player.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(3) }
        stub.FireEvent("UNIT_SPELLCAST_START", "player")
        stub.RunTimers()
    end },
    heallook = { about = "an incoming heal on the player frame in a look: [glow|flow|flat][,over: bigger than the health missing][,raid: test mode's raid][,split: your heals in their own color]", open = function(DUI, arg)
        local look, a, b = string.match(arg or "", "^(%a*),?(%a*),?(%a*)$")
        local has = { [a or ""] = true, [b or ""] = true }
        stub.HealCalc()
        DUI:Set("UnitFrames", "colors.healStyle", (look ~= "" and look) or "glow")
        if has.split then DUI:Set("UnitFrames", "colors.ownHealPaint", "custom") end
        DUI:Set("UnitFrames", "player.portrait", "none")
        if has.raid then
            DUI.SetTestMode(true)
            DUI.SetTestSolo({ "raid" })
            stub.RunTimers()
            local box = CreateFrame("Frame", nil, UIParent)
            box:SetPoint("TOPLEFT", DUI:GetModule("UnitFrames").ns.Raid.holder, "TOPLEFT", -20, 20)
            box:SetPoint("BOTTOMRIGHT", DUI:GetModule("UnitFrames").ns.Raid.holder, "BOTTOMRIGHT", 20, -20)
            return box
        end
        local p = stub.units.player
        p.maxHealth, p.absorbs = 1000, 0
        if has.over then p.health, p.incoming = 840, 400 else p.health, p.incoming = 460, 240 end
        if has.split then p.incomingMine = p.incoming / 2 end
        stub.EnterCombat()
        -- The fake game sizes nothing from its anchors, so the heal bars learn
        -- the health bar's size here, as the client tells them.
        local pf = DaylightUIFrame_player
        local T = DUI.Pixel.Px(pf, DUI.Style.BorderPx(pf))
        pf.health:GetScript("OnSizeChanged")(pf.health, pf:GetWidth() - 2 * T, pf:GetHeight() - 2 * T - pf.power:GetHeight() - 2)
        stub.FireEvent("UNIT_HEALTH", "player")
        stub.FireEvent("UNIT_HEAL_PREDICTION", "player")
        stub.RunTimers()
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", DaylightUIFrame_player, "TOPLEFT", -30, 30)
        box:SetPoint("BOTTOMRIGHT", DaylightUIFrame_player, "BOTTOMRIGHT", 60, -30)
        return box
    end },
    portraits = { about ="player and target in a fight, Socket: [round|square|angled|classic|free|bare|bareglow][,border px][,light]", open = function(DUI, arg)
        local how, px, ring, nolevel, grad = string.match(arg or "", "^(%a*),?(%d*),?(%a*),?(%a*),?(%a*)$")
        if grad == "grad" then
            DUI:Set("general", "accent", "gradient")
            DUI:Set("general", "gradientBorder", true)
        end
        if px ~= "" then DUI:Set("general", "borderPx", tonumber(px)) end
        if ring ~= "" then
            DUI:Set("UnitFrames", "player.portraitRing", ring)
            DUI:Set("UnitFrames", "target.portraitRing", ring)
        end
        DUI:Set("UnitFrames", "player.showLevel", nolevel ~= "nolevel")
        for _, id in ipairs({ "player", "target" }) do
            if how == "square" or how == "angled" then DUI:Set("UnitFrames", id .. ".portraitShape", how) end
            if how == "classic" then DUI:Set("UnitFrames", id .. ".portraitLook", "classic") end
            if how == "bare" or how == "bareglow" then DUI:Set("UnitFrames", id .. ".portraitLook", "bare") end
            if how == "bareglow" then DUI:Set("UnitFrames", id .. ".portraitGlow", true) end
            if how == "free" then DUI:Set("UnitFrames", id .. ".portraitAt", "free") end
        end
        stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                              class = "WARRIOR", power = 40, maxPower = 100, classification = how == "classic" and "elite" or nil }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.EnterCombat()
    end },
    redglow = { about = "the player in a fight, Soft glow in one teal color: [frame|ring|both|none] red glows,[free|classic],[noring: no red ring]", open = function(DUI, arg)
        local which, where, noring = string.match(arg or "", "^(%a*),?(%a*),?(%a*)$")
        DUI:Set("general", "glow", "soft")
        DUI:Set("general", "glowColor", "custom")
        DUI:Set("general", "glowCustom", { 0.1, 0.8, 0.8 })
        DUI:Set("UnitFrames", "player.threatGlow", which == "frame" or which == "both")
        DUI:Set("UnitFrames", "player.threatRingGlow", which == "ring" or which == "both")
        DUI:Set("UnitFrames", "player.showThreat", noring ~= "noring")
        if where == "free" then DUI:Set("UnitFrames", "player.portraitAt", "free") end
        if where == "classic" then DUI:Set("UnitFrames", "player.portraitLook", "classic") end
        stub.EnterCombat()
    end },
    ignite = { about = "the player's red glows lighting up in a fight and cooling after it (--gif): [free|classic],[nolit: Light the border off],[neon]", film = { open = 0.3, play = 2.2 }, open = function(DUI, arg)
        local where, lit, style = string.match(arg or "", "^(%a*),?(%a*),?(%a*)$")
        DUI:Set("general", "glow", style == "neon" and "neon" or "soft")
        DUI:Set("general", "glowColor", "custom")
        DUI:Set("general", "glowCustom", { 0.1, 0.8, 0.8 })
        if lit == "nolit" then DUI:Set("general", "glowLit", false) end
        DUI:Set("UnitFrames", "player.threatGlow", true)
        DUI:Set("UnitFrames", "player.threatRingGlow", true)
        DUI:Set("UnitFrames", "player.showThreat", false)
        if where == "free" then DUI:Set("UnitFrames", "player.portraitAt", "free") end
        if where == "classic" then DUI:Set("UnitFrames", "player.portraitLook", "classic") end
        stub.RunTimers()
        return DUI:GetModule("UnitFrames").ns.frames.player
    end, play = function()
        -- In the fight for a second, then out of it.
        stub.EnterCombat()
        local t = 0
        local clock = CreateFrame("Frame")
        clock:SetScript("OnUpdate", function(self, dt)
            t = t + dt
            if t >= 1 then
                self:SetScript("OnUpdate", nil)
                stub.LeaveCombat()
            end
        end)
    end },
    partyglow = { about = "test mode's party with a border glow round its portraits: [soft|neon|...][,classic|thin: thin ring, no line, straight|hairline: a classic hairline ring with its own glow]", open = function(DUI, arg)
        local style, how = string.match(arg or "", "^(%a*),?(%a*)$")
        if how == "classic" then DUI:Set("UnitFrames", "party.portraitLook", "classic") end
        if how == "thin" then
            DUI:Set("UnitFrames", "party.portraitRingWidth", "thin")
            DUI:Set("UnitFrames", "party.portraitRingLine", false)
            DUI:Set("UnitFrames", "party.portraitShade", false)
            DUI:Set("UnitFrames", "party.slant", false)
        end
        if how == "hairline" then
            -- A classic hairline ring with its own soft glow in the unit's
            -- color, on a thick accent border, as a player had it.
            DUI:Set("general", "accent", "customGradient")
            DUI:Set("general", "accentGradient.c1", { 0.51, 0.23, 0.67 })
            DUI:Set("general", "accentGradient.c2", { 0.25, 0.63, 0.64 })
            DUI:Set("general", "borderColor", "accent")
            DUI:Set("general", "borderPx", 4)
            DUI:Set("general", "shadowPx", 0)
            DUI:Set("general", "heavyBorder", false)
            DUI:Set("UnitFrames", "party.portraitLook", "classic")
            DUI:Set("UnitFrames", "party.portraitRingWidth", "hairline")
            DUI:Set("UnitFrames", "party.portraitRingLine", false)
            DUI:Set("UnitFrames", "party.portraitRing", "light")
            DUI:Set("UnitFrames", "party.portraitShade", false)
            DUI:Set("UnitFrames", "party.slant", false)
            DUI:Set("UnitFrames", "party.height", 36)
            DUI:Set("UnitFrames", "party.portraitScale", 0.95)
            DUI:Set("UnitFrames", "party.portraitX", -1)
            DUI:Set("UnitFrames", "party.glowPortrait.glowColor", "unit")
            DUI:Set("UnitFrames", "party.glowPortrait.glowPart", "soft")
            DUI:Set("UnitFrames", "party.shell.own", true)
            DUI:Set("UnitFrames", "party.shell.borderPx", 7)
            DUI:Set("UnitFrames", "party.shell.cornerPx", 10)
            DUI:Set("UnitFrames", "party.shell.shadowPx", 3)
        end
        -- Test mode closes in a fight, so the glow without glowSetUp's pull.
        style = style ~= "" and style or "soft"
        DUI:Set("general", "glow", style)
        DUI:Set("general", "glowPx", DUI.ShellGlow.PRESETS[style].px)
        DUI:Set("general", "glowAlpha", DUI.ShellGlow.PRESETS[style].a)
        stub.RunTimers()
        DUI.SetTestSolo({ "party" })
        stub.RunTimers()
        local holder = DUI:GetModule("UnitFrames").ns.Party.holder
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", holder, "TOPLEFT", -40, 30)
        box:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 20, -30)
        return box
    end },
    bgportrait = { about = "a battleground: you and an enemy player whose classes the game hides, class icons [round|square]", open = function(DUI, arg)
        for _, id in ipairs({ "player", "target" }) do
            if arg == "square" then DUI:Set("UnitFrames", id .. ".portraitShape", "square") end
        end
        stub.units.player.classHidden = true
        stub.units.target = { name = "Moo", health = 640, maxHealth = 1000, reaction = 2, level = 60, isPlayer = true,
                              class = "DRUID", classHidden = true, power = 40, maxPower = 100 }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.EnterCombat()
    end },
    npcicons = { about = "NPC icons: a beast target and a friendly focus [square: square portraits] [nobg: the DaylightUI no background set] [nobgbare: that set on the No background look]", open = function(DUI, arg)
        for _, id in ipairs({ "player", "target", "focus" }) do
            if arg == "square" then DUI:Set("UnitFrames", id .. ".portraitShape", "square") end
            if arg == "nobgbare" then DUI:Set("UnitFrames", id .. ".portraitLook", "bare") end
        end
        if arg and arg:find("nobg") then
            DUI:Set("UnitFrames", "portraits.icons", "daylightbare")
            DUI:Set("UnitFrames", "portraits.npcLook", "daylightbare")
        end
        stub.units.target = { name = "Timber Wolf", health = 640, maxHealth = 1000, reaction = 2, level = 12,
                              isPlayer = false, creatureType = "Beast", creatureTypeID = 1 }
        stub.units.focus = { name = "Innkeeper Farley", health = 1000, maxHealth = 1000, reaction = 5, level = 30,
                             isPlayer = false, creatureType = "Humanoid", creatureTypeID = 7 }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.FireEvent("PLAYER_FOCUS_CHANGED")
        stub.EnterCombat()
    end },
    specboard = { about = "retail's Portrait Icons page: every spec on one board [class|npc]", game = "retail", world = "retailworld",
        without = { "actionbars", "bags", "quests", "auctionhouse" }, before = function(RW)
            RW.Player({ class = "WARRIOR", spec = 1 })
            stub.installedAddOns.JiberishIcons = true
        end, open = function(DUI, arg)
            stub.addonMeta.JiberishIcons = { Title = "Jiberish Fabled Icons" }
            DUI:Set("UnitFrames", "portraits.icons", arg == "class" and "daylight" or "daylightspec")
            DUI.OptionsPanel.Show("UnitFrames.portraits")
            if arg == "npc" then DUI:GetModule("UnitFrames").ns.SpecBoard.Pick(nil, nil) end
            return _G.DaylightUIOptions
        end },
    portraiticons = { about = "Forever's Portrait Icons page: every talent tree on one board, with Jiberish [class|npc]", before = function()
        stub.installedAddOns.JiberishIcons = true
    end, open = function(DUI, arg)
        stub.addonMeta.JiberishIcons = { Title = "Jiberish Fabled Icons" }
        DUI:Set("UnitFrames", "portraits.icons", arg == "class" and "daylight" or "daylightspec")
        DUI.OptionsPanel.Show("UnitFrames.portraits")
        if arg == "npc" then DUI:GetModule("UnitFrames").ns.SpecBoard.Pick(nil, nil) end
        return _G.DaylightUIOptions
    end },
    specask = { about = "the question a Forever player gets once about spec icons [bare]", open = function(DUI, arg)
        stub.units.player = { name = "Me", isPlayer = true, class = "DRUID", health = 5, maxHealth = 10 }
        DUI:Set("general", "motion", false)   -- the words settled, not mid-fade
        DUI:Set("UnitFrames", "portraits.icons", "daylight")
        stub.Dismiss()
        if arg == "bare" then DUI:Set("UnitFrames", "portraits.icons", "daylightbare") end
        if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
        DUI.DB.Root().specIconsAsked = nil
        DUI.DB.fresh = false
        DUI.DB.Active().unsaved = nil
        DUI:GetModule("UnitFrames").ns.SpecBoard.Ask()
        return _G.DaylightUIAsk
    end },
    portraitlooks = { about ="player and target faces, square portraits in a fight: [classic|socket],[normal|hairline|none],[square|wide|tall]", open = function(DUI, arg)
        local look, width, box = string.match(arg or "", "^(%a*),?(%a*),?(%a*)$")
        for _, id in ipairs({ "player", "target" }) do
            DUI:Set("UnitFrames", id .. ".portrait", "2d")
            DUI:Set("UnitFrames", id .. ".portraitShape", "square")
            DUI:Set("UnitFrames", id .. ".portraitLook", look ~= "" and look or "classic")
            DUI:Set("UnitFrames", id .. ".portraitRingWidth", width ~= "" and width or "hairline")
            DUI:Set("UnitFrames", id .. ".portraitBox", box ~= "" and box or "wide")
        end
        stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                              class = "WARRIOR", power = 40, maxPower = 100 }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.EnterCombat()
        stub.UnitWatch()
        stub.RunTimers()
        local frames = DUI:GetModule("UnitFrames").ns.frames
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", frames.player, "TOPLEFT", -70, 50)
        box:SetPoint("BOTTOMRIGHT", frames.target, "BOTTOMRIGHT", 70, -40)
        return box
    end },
    elitebare = { about = "an elite target with no portrait and the name on the bar, marked, in a fight with aggro [party: in a group, threat % tag up] [nolevel: no level badge]", open = function(DUI, arg)
        DUI:Set("UnitFrames", "target.portrait", "none")
        DUI:Set("UnitFrames", "target.nameOnBar", true)
        if arg == "nolevel" then DUI:Set("UnitFrames", "target.showLevel", false) end
        if arg == "party" then stub.SetGroup(true, false, 2); stub.units.party1 = { name = "Brin", isPlayer = true, class = "PRIEST" } end
        stub.units.target = { name = "Torol Sadeas", health = 900, maxHealth = 1000, reaction = 2, level = 62,
                              class = "WARLOCK", power = 40, maxPower = 100, classification = "elite", raidTarget = 8,
                              threat = 3, threatPct = 100, combat = true }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.EnterCombat()
        stub.UnitWatch()
        stub.FireEvent("UNIT_THREAT_SITUATION_UPDATE", "player")
        stub.RunTimers()
        -- Crop with room round the frame, so pieces past its edges show.
        local t = DUI:GetModule("UnitFrames").ns.frames.target
        -- The fake game never runs OnSizeChanged, which sizes the badge's art.
        t.crest:GetScript("OnSizeChanged")(t.crest, t.crest:GetWidth())
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", t, "TOPLEFT", -60, 60)
        box:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 60, -40)
        return box
    end },
    portraitask = { about = "the New portrait mode question a returning player sees", before = function()
        _G.DaylightUIDB = { version = "1.9.6", notesSeen = "1.9.6", installerSeen = true,
            profileData = { ["DPS/Tank"] = { general = {}, positions = {}, modules = { UnitFrames = { groupFrames = 20 } } } } }
    end, open = function(DUI)
        -- It opens by itself a few seconds after login: answer anything before it.
        for _ = 1, 5 do
            local asking = DUI.Widgets.Asking()
            if not asking or asking.key == "portraitLook" then break end
            stub.Answer(false)
        end
        DUI:GetModule("UnitFrames").ns.Socket.Ask()
        return _G.DaylightUIAsk
    end },
    leveltext = { about = "player and target level numbers with their own look: [size px][,font][,white|class|custom][,bare: circle off][,classic]", open = function(DUI, arg)
        local px, font, color, bare, look = string.match(arg or "", "^(%d*),?(%w*),?(%a*),?(%a*),?(%a*)$")
        DUI:Set("UnitFrames", "player.showLevel", true)
        for _, id in ipairs({ "player", "target" }) do
            if px ~= "" then DUI:Set("UnitFrames", id .. ".levelTextSize", tonumber(px)) end
            if font ~= "" then DUI:Set("UnitFrames", id .. ".media.levelFont", font) end
            if color ~= "" then
                DUI:Set("UnitFrames", id .. ".levelCustom", { 0.35, 0.85, 1 })
                DUI:Set("UnitFrames", id .. ".levelColor", color)
            end
            if bare == "bare" then DUI:Set("UnitFrames", id .. ".levelCircle", false) end
            if look == "classic" then DUI:Set("UnitFrames", id .. ".portraitLook", "classic") end
        end
        stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                              class = "WARRIOR", power = 40, maxPower = 100 }
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.UnitWatch()   -- the game's unit watch shows the target frame
        stub.RunTimers()
        local frames = DUI:GetModule("UnitFrames").ns.frames
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", frames.player, "TOPLEFT", -90, 60)
        box:SetPoint("BOTTOMRIGHT", frames.target, "BOTTOMRIGHT", 90, -70)
        return box
    end },
    playerlevel = { about = "the player frame's level badge in test mode, cast bar and swing timers up: [ring|foot|any spot] [,classic]", open = function(DUI, arg)
        local pos, look = (arg or ""):match("^([^,]*),?(.*)$")
        DUI:Set("UnitFrames", "player.showLevel", true)
        if pos ~= "" then DUI:Set("UnitFrames", "player.levelPos", pos) end
        if look ~= "" then DUI:Set("UnitFrames", "player.portraitLook", look) end
        stub.RunTimers()
        DUI.SetTestMode(true)
        stub.RunTimers()
        local f = DUI:GetModule("UnitFrames").ns.frames.player
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", f, "TOPLEFT", -90, 60)
        box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 30, -70)
        return box
    end },
    midcast = { about = "the player's cast bar between the frames, the swing timers fanning out under it", open = function(DUI)
        DUI:Set("UnitFrames", "playerCastbar.at", "middle")
        stub.RunTimers()
        DUI.SetTestMode(true)
        stub.RunTimers()
    end },
    instant = { about = "an instant on your cast bar (Show instant casts): full, its light halfway across [middle: between the frames]", open = function(DUI, arg)
        if arg == "middle" then DUI:Set("UnitFrames", "playerCastbar.at", "middle") end
        DUI:Set("UnitFrames", "casts.instant", true)
        stub.RunTimers()
        stub.spells = { [2136] = { name = "Fire Blast" } }
        C_Spell.GetSpellCooldown = function() return { isActive = true, isEnabled = true, startTime = 0, duration = 0 } end
        C_Spell.GetSpellCooldownDuration = function()
            local d = C_DurationUtil.CreateDuration()
            d:SetTimeSpan(GetTime(), GetTime() + 1.5)
            return d
        end
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 2136)
        local ns = DUI:GetModule("UnitFrames").ns
        local h = ns.playerCastbar
        local d = DUI.Motion.Driver()
        for _ = 1, 6 do if d then stub.RunOnUpdate(d, 1 / 60) end end
        h.slide:Jump(1)
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", ns.frames.player, "TOPLEFT", -80, 60)
        box:SetPoint("BOTTOMRIGHT", ns.frames.player, "BOTTOMRIGHT", 40, -80)
        return box
    end },
    druidbars = { about = "a druid's form bars by the player frame, a cast up: [under|over|pills][,cat|bear] (default under, caster form)", before = function()
        stub.units.player = { name = "Tester", isPlayer = true, class = "DRUID", powerType = 0, powerToken = "MANA",
                              mana = 640, maxMana = 1000, power = 0, maxPower = 100, health = 800, maxHealth = 1000 }
        stub.knownSpells[5487], stub.knownSpells[768] = true, true
        stub.units.pet = nil
    end, open = function(DUI, arg)
        local layout, form = (arg or ""):match("^([^,]*),?(.*)$")
        if layout ~= "" then DUI:Set("UnitFrames", "druid.layout", layout) end
        DUI:Set("UnitFrames", "druid.furor", 3)
        if form == "noswing" then DUI:Set("UnitFrames", "swing.enabled", false); form = "" end
        if form == "off" then DUI:Set("UnitFrames", "druid.enabled", false); form = "" end
        stub.RunTimers()
        local ns = DUI:GetModule("UnitFrames").ns
        -- Left Cat Form with 70 energy 3 s ago: 42 + 18 = 60 back, the clock still climbing.
        local st = ns.DruidBars.state
        st.energy = { base = 70, accrued = 3, since = GetTime() }
        ns.DruidBars.Values(true)
        if form == "cat" or form == "bear" then
            stub.units.player.powerType = form == "cat" and 3 or 1
            stub.units.player.powerToken = form == "cat" and "ENERGY" or "RAGE"
            stub.units.player.power = form == "cat" and 80 or 25
            stub.FireEvent("UNIT_DISPLAYPOWER", "player")
        end
        stub.units.player.cast = { name = "Regrowth", notInterruptible = false, duration = stub.Duration(2) }
        stub.FireEvent("UNIT_SPELLCAST_START", "player")
        stub.RunTimers()
        local box = CreateFrame("Frame", nil, UIParent)
        -- A druid has no pet: the fake game's pet frame stays out of the picture.
        if ns.frames.pet then ns.frames.pet:Hide() end
        box:SetPoint("TOPLEFT", ns.frames.player, "TOPLEFT", -80, 70)
        box:SetPoint("BOTTOMRIGHT", ns.frames.player, "BOTTOMRIGHT", 40, -90)
        return box
    end },
    swingcast = { about = "the swing timer inside the cast bar: [dual|main|ranged|cast|off][,below|above|middle|free] (off: its own bars)", before = function()
        stub.units.player = { name = "Tester", isPlayer = true, class = "WARRIOR", powerType = 1, powerToken = "RAGE",
                              power = 40, maxPower = 100, health = 800, maxHealth = 1000 }
    end, open = function(DUI, arg)
        local kind, at = (arg or ""):match("^([^,]*),?(.*)$")
        if kind == "" then kind = "dual" end
        if at == "" then at = "below" end
        stub.swing.speeds = { 2.6, 1.8, 3.0 }
        stub.FireEvent("UNIT_ATTACK_SPEED", "player")
        DUI:Set("UnitFrames", "swing.inCast", kind ~= "off")
        DUI:Set("UnitFrames", "swing.visibility", "always")
        DUI:Set("UnitFrames", "swing.ranged", kind == "ranged" or kind == "off")
        if kind == "main" then DUI:Set("UnitFrames", "swing.offHand", false) end
        if kind == "ranged" then
            DUI:Set("UnitFrames", "swing.mainHand", false)
            DUI:Set("UnitFrames", "swing.offHand", false)
        end
        if at ~= "below" then DUI:Set("UnitFrames", "playerCastbar.at", at) end
        stub.RunTimers()
        local ns = DUI:GetModule("UnitFrames").ns
        local h, cb = ns.swing, ns.playerCastbar
        if kind == "cast" then
            stub.units.player.cast = { name = "Slam", notInterruptible = false, duration = stub.Duration(1.5) }
            stub.FireEvent("UNIT_SPELLCAST_START", "player")
            stub.Advance(0.6)
        else
            DUI.SetTestMode(true)
        end
        stub.RunTimers()
        for _, s in ipairs({ h.slide, h.split, h.cover, cb.slide }) do stub.RunOnUpdate(s.driver, 1) end
        local d = DUI.Motion.Driver()
        for _ = 1, 30 do if d then stub.RunOnUpdate(d, 1 / 60) end end
        local on = (at == "below" or at == "above") and ns.frames.player or cb
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", on, "TOPLEFT", -30, at == "above" and 60 or 20)
        box:SetPoint("BOTTOMRIGHT", on, "BOTTOMRIGHT", 30, at == "below" and -50 or -30)
        return box
    end },
    padhud = { about = "the game's controller bars in the Daylight look [held: the left trigger's bar grown]", open = function(DUI, mode)
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
        local main = require("fake_padbars").Install()
        local slot = 0
        for _, bar in pairs(main.PageUnit.actionBars) do
            for i, b in ipairs(bar.actionButtons) do
                slot = slot + 1
                b.action = 300 + slot
                if i % 3 ~= 0 then
                    b.icon:SetTexture(135808 + slot)
                    stub.slots[b.action] = { texture = 135808 + slot }
                end
            end
        end
        DUI.Fire("PadChanged")
        stub.RunTimers()
        if mode == "held" then GamepadActionBarStyleUtil.ApplyExpandedActionBarStyle(main.PageUnit.actionBars.leftBar) end
        return main
    end },
    padbars = { about = "Daylight UI's own controller bars, the Cross layout [held: LT held, its set bloomed; row: every set in a Row, empty slots left out]", open = function(DUI, mode)
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
        local Fake = require("fake_padbars")
        local main = Fake.Install()
        for _, bar in pairs(main.PageUnit.actionBars) do
            for i, b in ipairs(bar.actionButtons) do
                if b.action and b.action > 0 and i % 3 ~= 0 then stub.slots[b.action] = { texture = 135808 + b.action } end
            end
        end
        DUI.DB.General().padFeatures = true
        if mode == "row" then
            for _, set in ipairs({ "top", "left", "right", "bottom" }) do
                DUI:Set("ActionBars", "padBars.sets." .. set .. ".shape", "row")
                DUI:Set("ActionBars", "padBars.sets." .. set .. ".empty", false)
            end
        end
        DUI.Fire("PadChanged")
        stub.RunTimers()
        if mode == "held" then
            Fake.Hold(main, true)
            local PB = stub.actionbars.PadBars
            stub.RunOnUpdate(PB.poller, PB.POLL)
            local d = DUI.Motion.Driver()
            for _ = 1, 600 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
        end
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetSize(640, 420)
        box:SetPoint("CENTER", stub.actionbars.PadBars.holder, "CENTER")
        return box
    end },
    padwheel = { about = "the controller's menu wheel as a ring of buttons [point: one pointed at; own: page 3 with Daylight UI's button pointed at]", open = function(DUI, mode)
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
        require("fake_padbars").Install()
        local WF = require("fake_padwheel")
        WF.Reset()
        local w = WF.Wheel()
        DUI:Set("ActionBars", "padHud.enabled", true)
        DUI.Fire("PadChanged")
        stub.RunTimers()
        local PW = stub.actionbars.PadWheel
        WF.Open(mode == "own" and 3 or nil)
        stub.RunOnUpdate(PW.holder, PW.POLL)
        if mode == "point" or mode == "own" then
            WF.Point(3)
            stub.RunOnUpdate(PW.holder, PW.POLL)
        end
        local d = DUI.Motion.Driver()
        for _ = 1, 600 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetSize(520, 520)
        box:SetPoint("CENTER", PW.holder, "CENTER")
        return box
    end },
    panel = { about = "the info panel: meter and threat meter out [left: moved to the top-left, so they come out of its right side]", open = function(DUI, side)
        DUI:Set("InfoPanel", "meter.enabled", true)
        if side == "left" then
            DUI.DB.Positions().infopanel = { -600, 250 }
            DUI.Movers.Apply("infopanel")
        end
        DUI.SetTestSolo({ "meter", "threat", "datatexts" })
        DUI.SetTestMode(true)
    end },
    meters = { about = "the meters: the panel's, a healing window, a threat window and the threat meter beside the panel", open = function(DUI)
        DUI:Set("InfoPanel", "meter.enabled", true)
        local W = DUI:GetModule("InfoPanel").ns.Windows
        W.Add("healing")
        W.Add("threat")
        local s = W.Add("summary")
        DUI.DB.Positions()["infopanel.meter." .. s] = { -200, 0 }
        DUI.SetTestSolo({ "meter", "threat", "meters", "datatexts" })
        DUI.SetTestMode(true)
    end },
    xporbs = { about = "XP orbs from a kill on a nameplate: bloom on the plate, hand off on the way to the XP bar (--gif) [bad: the cursor's guess far off]", film = { open = 0.2, play = 2.6 }, open = function(DUI)
        _G.UnitLevel = function() return 23 end
        _G.UnitXP = function() return 300 end
        _G.UnitXPMax = function() return 1200 end
        stub.FireEvent("PLAYER_XP_UPDATE")
    end, play = function(DUI, arg)
        local ns = DUI:GetModule("InfoPanel").ns
        -- The fake game lays nothing out: the bar's middle as the picture draws it.
        ns.XP.bar.__center = { UIParent:GetWidth() - 135, UIParent:GetHeight() - 20 }
        local plate = CreateFrame("Frame", "NamePlate1", UIParent)
        plate:SetSize(110, 12)
        plate:SetPoint("CENTER", UIParent, "CENTER", 160, 40)
        local bar = plate:CreateTexture(nil, "ARTWORK")
        bar:SetAllPoints(plate)
        bar:SetColorTexture(0.8, 0.28, 0.24, 0.9)
        local cx, cy = UIParent:GetWidth() / 2 + 160, UIParent:GetHeight() / 2 + 40 - 20
        if arg == "bad" then cx, cy = cx - 260, cy + 120 end
        ns.XPSource.Resolve = function(_, fn) fn({ kind = "kill", x = cx, y = cy, known = true, plate = plate }) end
        _G.UnitXP = function() return 540 end
        ns.XPOrbs.Gain({ from = 300, to = 540, max = 1200, gain = 240 })
    end },
    meterhover = { about = "the panel meter with its header on mouseover: the mouse comes onto it (--gif)", open = function(DUI)
        DUI:Set("InfoPanel", "meter.enabled", true)
        DUI:Set("InfoPanel", "meter.header", "hover")
        DUI.SetTestSolo({ "meter" })
        DUI.SetTestMode(true)
        return _G.DaylightUIInfoPanel
    end, play = function(DUI)
        local area = DUI:GetModule("InfoPanel").ns.Panel.meterArea
        area.IsMouseOver = function() return true end
        area:GetScript("OnEnter")(area)
    end },
    breakdown = { about = "the breakdown window: a click on the meter's first player [targets: its Targets tab]", open = function(DUI, tab)
        DUI:Set("InfoPanel", "meter.enabled", true)
        DUI.SetTestSolo({ "meter" })
        DUI.SetTestMode(true)
        local ns = DUI:GetModule("InfoPanel").ns
        ns.Meter.Draw()
        ns.BreakdownWindow.Open(ns.Meter, ns.Meter.rows[1].src)
        if tab then ns.BreakdownWindow.Show(tab) end
    end },
    travel = { about = "retail: the Hearthstone text's travel menu, a mage's [fight]", game = "retail", world = "retailworld",
      without = { "actionbars", "bags", "quests", "auctionhouse", "unitframes" },
      before = function(RW)
        RW.Player({ class = "MAGE", spec = 1 })
        local names = { [3561] = "Teleport: Stormwind", [446540] = "Teleport: Dornogal", [395277] = "Teleport: Valdrakken", [344587] = "Teleport: Oribos",
            [10059] = "Portal: Stormwind", [446534] = "Portal: Dornogal", [395289] = "Portal: Valdrakken", [344597] = "Portal: Oribos" }
        local maps = { [2805] = "Windrunner Spire", [585] = "Magisters' Terrace", [2874] = "Maisara Caverns" }
        local items = { [110560] = "Garrison Hearthstone", [140192] = "Dalaran Hearthstone", [253629] = "Personal Key to the Arcantina", [63206] = "Wrap of Unity" }
        local fly = { [8] = { 3561, 446540, 395277, 344587 }, [12] = { 10059, 446534, 395289, 344597 }, [246] = { 1254400, 1254572, 1254559 } }
        local I = _G.C_Item
        I.GetItemCount = function(id) return (id == 6948 or id == 63206) and 1 or 0 end
        I.GetItemNameByID = function(id) return items[id] end
        I.GetItemIconByID = function() return 134414 end
        I.GetItemCooldown = function(id) if id == 110560 then return GetTime(), 761, true end return 0, 0, true end
        I.IsEquippableItem = function(id) return id == 63206 end
        I.IsEquippedItem = function() return false end
        _G.PlayerHasToy = function(id) return items[id] ~= nil and id ~= 63206 end
        _G.GetRealZoneText = function(m) return maps[m] or "Here" end
        _G.GetFlyoutInfo = function(id) return "", "", fly[id] and #fly[id] or 0, true end
        _G.GetFlyoutSlotInfo = function(id, i) return fly[id][i], fly[id][i], true end
        _G.C_Housing = { GetPlayerOwnedHouses = function() end }
        _G.C_Spell = setmetatable({ GetSpellName = function(id) return names[id] end, GetSpellTexture = function() return 237509 end,
            GetSpellCooldown = function(id) local d = id >= 1254400 and id <= 1254572 return { startTime = d and GetTime() or 0, duration = d and 22320 or 0 } end },
            { __index = _G.C_Spell })
      end,
      open = function(DUI, arg)
        DUI:Set("InfoPanel", "data.slot4", "hearth")
        stub.RunTimers()
        -- A stand-in for the text, in the middle, where the whole list fits.
        local slot = CreateFrame("Button", nil, UIParent)
        slot:SetSize(90, 18)
        slot:SetPoint("TOP", UIParent, "TOP", 0, -60)
        stub.infopanel.Travel.Open(slot)
        stub.FireEvent("PLAYER_HOUSE_LIST_UPDATED", { { houseGUID = "h", neighborhoodGUID = "n", plotID = 1 } })
        if arg == "fight" then stub.EnterCombat() end
        stub.RunTimers()
        return DUI.Widgets.MenuRow(1):GetParent():GetParent():GetParent()
      end },
    databar = { about = "the data bar along the bottom of the screen [new: combat and volume in it] [ammo: ammo and shards in it]", open = function(DUI, arg)
        DUI:Set("InfoPanel", "databar.enabled", true)
        if arg == "new" then
            DUI:Set("InfoPanel", "databar.left4", "combat")
            DUI:Set("InfoPanel", "databar.right4", "volume")
            DUI:Set("InfoPanel", "databar.left3", "ilvl")
            DUI:Set("InfoPanel", "databar.left1", "hearth")
            DUI:Set("InfoPanel", "databar.right1", "professions")
            DUI:Set("InfoPanel", "databar.right3", "played")
        elseif arg == "ammo" then
            DUI:Set("InfoPanel", "databar.right3", "ammo")
            DUI:Set("InfoPanel", "databar.right4", "shards")
        end
        DUI.SetTestSolo({ "datatexts" })
        DUI.SetTestMode(true)
    end },
    bgtimers = { about = "the battleground timers sample [own: their own thick custom border] [start: the start bar, own border]", settle = 1, open = function(DUI, arg)
        if arg == "own" or arg == "start" then
            DUI:Set("QoL", "bgFrame.global", false)
            DUI:Set("QoL", "bgFrame.heavyBorder", true)
            DUI:Set("QoL", "bgFrame.borderPx", 5)
            DUI:Set("QoL", "bgFrame.borderColor", "custom")
            DUI:Set("QoL", "bgFrame.borderCustom", { 0.85, 0.25, 0.2 })
        end
        if arg == "start" or arg == "startplain" then
            stub.qol.Battleground.PreviewStart()
            return _G.DaylightUIBgTimers.start
        end
        DUI.SetTestSolo({ "bgtimers" })
        DUI.SetTestMode(true)
        return _G.DaylightUIBgTimers
    end },
    campfire = { about = "sitting by a campfire: the seconds left", open = function()
        stub.SetAuras("player", "HELPFUL", { { spellId = 1229739, name = "Welcoming Campfire",
            expirationTime = GetTime() + 60, duration = 60 } })
        stub.FireEvent("UNIT_AURA", "player")
    end },
    guide = { about = "the setup guide, as a new character meets it [picked|mine|keep: the opening with a card picked] [q:<id>|finish|full]", guide = true, settle = 3.5,
        open = function(DUI, page)
            local I = DUI.Installer
            if page == "keep" then
                -- A set-up character's run: Keep my setup first, picked.
                I.Mark("skipped")
                DUI.InstallerUI.QuietHide()
                I.flow = nil
            end
            if not (DUI.InstallerUI.IsShown() and I.flow) then I.Show() end
            stub.RunTimers()
            local w = I.pages and I.pages.welcome
            if page == "picked" and w then w.Pick("DPS/Tank", true)
            elseif page == "mine" and w then w.Pick("mine", true)
            elseif page == "finish" then
                -- After Make it mine with three picks changed, as the reference shows.
                I.Start("tour")
                I.Pick(I.QuestionById("accent"), "gradient")
                I.Pick(I.QuestionById("font"), "russo")
                I.Pick(I.QuestionById("bars"), "sides")
                I.ToFinish()
                -- The fake game has no Edit Mode layouts to write: show it as saved.
                if not I.flow.finished then
                    I.flow.finished, I.flow.reload = true, true
                    I.pages.finish.Refresh()
                end
            elseif page == "full" then
                -- Finish found the game's 5 account layouts taken: the list to delete one from.
                I.Start("tour")
                I.ToFinish()
                local E = DUI.EditMode
                E.MaxLayouts = function() return 5 end
                E.AccountLayouts = function() return {
                    { name = "DaylightUI - Old Raid", index = 3, leftover = true },
                    { name = "DaylightUI - DPS/Tank", index = 4, profile = "DPS/Tank" },
                    { name = "Arena", index = 5, active = true },
                    { name = "Questing", index = 6 },
                    { name = "DaylightUI - Tank 2", index = 7, leftover = true } } end
                I.flow.finished, I.flow.full = false, true
                I.pages.finish.Refresh()
                I.pages.finish.Play()
            elseif page and page:find("^q") then
                -- q:<question id>, e.g. q:font; q:clash is Plater on beside the nameplates.
                local id = page:match("^q:(.+)") or "role"
                if id == "clash" then
                    stub.installedAddOns = stub.installedAddOns or {}
                    stub.installedAddOns.DaylightUI_Nameplates, stub.installedAddOns.Plater = true, true
                    stub.loadedAddOns.Plater, stub.loadedAddOns.DaylightUI_Nameplates = true, true
                    id = "clash:Plater"
                end
                I.Start("tour")
                I.Go("q:" .. id)
            elseif page == "plugin" then
                -- A plugin's own page (API AddSetupStep) in the walk, after the questions.
                DUI.API.For("Angler").AddSetupStep({ id = "look", title = "Angler", desc = "How the fishing bar looks.",
                    text = "Angler adds a fishing bar and a log of what you caught.",
                    buttons = { { text = "Set up chat", main = true, onClick = function() return "Chat set up" end } },
                    groups = { { label = "Size", rows = { { "general", "scale" } } } } })
                I.Start("tour")
                I.Go("Angler:look")
            end
            stub.RunTimers()
            return _G.DaylightUIInstaller
        end },
    duel = { about = "the setup guide's question page with plain panels as pictures [number of choices]", guide = true, settle = 3,
        open = function(DUI, n)
            n = tonumber(n) or 3
            local I, UI = DUI.Installer, DUI.InstallerUI
            if not (UI.IsShown() and I.flow) then I.Show() end
            local page = DUI.InstallerDuel.New(UI.Body())
            local names = { "One row", "Two rows", "Two rows and side bars", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten" }
            local q = { part = "Action bars", ask = "How many bars on screen?",
                what = "Your spells and abilities sit on these. You can add or move bars later.",
                step = 6, total = 14, nextText = "Next", current = n >= 5 and "c1" or "c2", choices = {}, finish = function() end }
            for i = 1, n do
                q.choices[i] = { key = "c" .. i, name = names[i], line = "A line for this one.", tag = i == 2 and "Daylight's pick" or nil,
                    picture = function(parent, w)
                        local f = CreateFrame("Frame", nil, parent); f:SetSize(w, w * 0.5625)
                        local t = f:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(f); t:SetColorTexture(0.25, 0.3, 0.45, 1)
                        return f
                    end,
                    closed = function(parent)
                        local f = CreateFrame("Frame", nil, parent); f:SetSize(14, 150)
                        local t = f:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(f); t:SetColorTexture(0.6, 0.45, 0.3, 1)
                        return f
                    end }
            end
            page.Set(q)
            UI.SetPage(page, { bare = true, still = true, veil = true })
            page.Play()
            return _G.DaylightUIInstaller
        end },
    glowsoft = { about = "the Soft border glow on the whole screen in a fight, a blue to pink accent, Border color Accent, 2 px [border: Match the border on the dark outline]", open = function(DUI, arg)
        glowSetUp(DUI, "soft", arg)
    end },
    glowneon = { about = "the Neon border glow on the whole screen in a fight, as glowsoft [border]", open = function(DUI, arg)
        glowSetUp(DUI, "neon", arg)
    end },
    whatsnew = { about = "what's new [pad: a controller player's, its switch on]", open = function(DUI, arg)
        if arg == "pad" then DUI.Welcome.PadOpen = function() return true end end
        DUI.Welcome.Show(); stub.RunTimers()
        if arg == "pad" then local p = DUI.Welcome.Page().pad; p:GetScript("OnClick")(p) end
        return _G.DaylightUIInstaller
    end },
    screen = { about = "the setup guide's small screen, 440 wide [healer|immersive|special|blueprint|calm|float|sides|middle]", guide = true,
        open = function(DUI, arg)
            local f = CreateFrame("Frame", nil, UIParent)
            f:SetSize(480, 288); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(f); bg:SetColorTexture(0.08, 0.08, 0.09, 1)
            local s = DUI.InstallerScreen.New(f, 440); s:SetPoint("CENTER")
            local roles = { healer = "Healer", immersive = "Immersive Preset", special = "Daylight Special", blueprint = "blueprint" }
            local state = { role = roles[arg] or "DPS/Tank", fight = true }
            if arg == "calm" or arg == "float" then state.calm, state.fight = arg, false end
            if arg == "immersive" then state.fight = false end
            if arg == "sides" then state.bars = "sides" end
            if arg == "middle" then state.cast = "middle" end
            s.Set(state, true)
            return f
        end },
    ccalert = { about = "the crowd control alert [secret: as under restrictions]", world = "locworld",
        before = function(LW) LW.Install() end, open = function(_, kind, LW)
            local dur = { "a duration object" }
            local v = kind == "secret" and stub.Secret or function(x) return x end
            stub.RunTimers()
            LW.Land(_G.LossOfControlFrame, v(LOSS_OF_CONTROL_DISPLAY_STUN), v(135860), v("4.2"), 2, dur)
            local h = _G.LossOfControlFrame
            return h
        end },
    talkinghead = { about = "retail's talking head, two of four lines in [long: many words; one: a single line; sample: test mode]",
        game = "retail", world = "headworld", before = function(HW) HW.Install() end, open = function(DUI, kind, HW)
            stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
            stub.RunTimers()
            local Head = stub.skins.TalkingHead
            if kind == "sample" then
                DUI.SetTestMode(true)
                stub.RunTimers()
                return Head.sample
            end
            local words = "The elements are restless, champion. Something stirs beneath the Maelstrom, and they will not name it."
            if kind == "long" then words = words .. " Go to the Earthen Ring at once, tell them what you have seen here, and do not come back without an answer. I will hold the shore until then." end
            HW.Say({ name = "Thrall", text = words, line = 0, lines = kind == "one" and 1 or 4, new = true, duration = 8 })
            local d = DUI.Motion.Driver()
            for _ = 1, 30 do stub.RunOnUpdate(d, 0.05) end
            if kind ~= "one" then
                HW.Say({ name = "Thrall", text = words, line = 1, lines = 4, duration = 8 })
                for _ = 1, 30 do stub.RunOnUpdate(d, 0.05) end
            end
            -- The game's fade in, which the fake one doesn't run.
            HW.frame.MainFrame.Model:SetAlpha(1)
            HW.frame.MainFrame.CloseButton:SetAlpha(1)
            return Head.frame
        end },
    transmog = { about = "retail: the transmog window's outfits and choices, the first looked at, the second worn [hover: the third under the mouse] [gear: your own gear worn]",
        game = "retail", world = "transmogworld", without = { "unitframes", "infopanel", "nameplates", "chat", "actionbars", "bags", "quests", "auctionhouse" }, before = function(TW) TW.Install() end, open = function(_, kind, TW)
            stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
            stub.RunTimers()
            TW.frame:Show()
            stub.RunTimers()
            local SK = stub.skins
            for _ = 1, 10 do stub.RunOnUpdate(SK.Kit.walker, 0.02) end
            if kind == "gear" then TW.Wear(nil) end
            stub.RunOnUpdate(SK.Kit.quietPoller, 0.02)
            if kind == "hover" then
                for _, b in ipairs({ TW.rows[3].OutfitButton, TW.rows[3].OutfitIcon }) do b:GetScript("OnEnter")(b) end
            end
            return TW.frame
        end },
    loot = { about = "the loot window on a corpse [long: enough to scroll]", world = "lootworld",
        before = function(LW) LW.Install() end, open = function(_, kind, LW)
            stub.RunTimers()
            local slots = LW.Corpse()
            if kind == "long" then
                slots[#slots + 1] = { name = "Blood-Soaked Legplates of the Forgotten King", link = "item:2", quality = 3, icon = 134584 }
                slots[#slots + 1] = { name = "Bent Spoon", quality = 0, icon = 133747 }
            end
            LW.Open(_G.LootFrame, slots)
            stub.RunTimers()
            return _G.LootFrame
        end, play = function(_, _, LW) LW.Take(_G.LootFrame, 3) end },
    rolls = { about = "loot roll cards: one waiting on you, one picked, one won [raid: one card, 40 players, 16 picked] [glow|neon: with that border glow on]", world = "rollworld",
        before = function(RW) RW.Install(); RW.GameFrames() end, open = function(DUI, mode, RW)
            if mode == "glow" or mode == "neon" then
                local style = mode == "neon" and "neon" or "soft"
                DUI:Set("general", "glow", style)
                DUI:Set("general", "glowPx", DUI.ShellGlow.PRESETS[style].px)
                DUI:Set("general", "glowAlpha", DUI.ShellGlow.PRESETS[style].a)
                -- A player's look: a black border at 0.8, big corners, no shadow, Light the border off.
                DUI:Set("general", "borderPx", 4)
                DUI:Set("general", "cornerPx", 24)
                DUI:Set("general", "shadowPx", 0)
                DUI:Set("general", "shadowAlpha", 0)
                DUI:Set("general", "heavyBorder", false)
                DUI:Set("general", "borderColor", "custom")
                DUI:Set("general", "borderCustom", { 0, 0, 0 })
                DUI:Set("general", "borderAlpha", 0.8)
                DUI:Set("general", "glowLit", false)
                DUI:Set("general", "glowAlpha", 0.75)
                DUI:Set("general", "glowPx", 9)
                DUI:Set("general", "glowColor", "accent")
                DUI:Set("general", "accent", "customGradient")
                DUI:Set("general", "accentGradient.count", 2)
                DUI:Set("general", "accentGradient.c1", { 0.506, 0.227, 0.675 })
                DUI:Set("general", "accentGradient.c2", { 0.255, 0.631, 0.643 })
                mode = nil
            end
            stub.RunTimers()
            if mode == "raid" then
                local raid = {}
                for i = 1, 40 do raid[i] = { name = "Raider" .. i, class = "WARRIOR", self = i == 1 } end
                local id = RW.Drop({ name = "Imbued Plate Greaves", link = "|cffa335ee|Hitem:19145|h[Imbued Plate Greaves]|h|r", quality = 4, players = raid })
                stub.RunTimers()
                local St = stub.skins.RollStack
                St.Layout()
                for _, card in ipairs(St.Cards()) do card.buttons.greed:Click() end
                for i = 2, 9 do RW.Pick(id, "Raider" .. i, "greed") end
                for i = 10, 14 do RW.Pick(id, "Raider" .. i, "need") end
                RW.Pick(id, "Raider15", "pass"); RW.Pick(id, "Raider16", "pass")
                stub.RunTimers(); St.Layout(); stub.RunTimers()
                return St.frame
            end
            local five = { { name = "Ashka", class = "MAGE" }, { name = "Brynn", class = "PALADIN", self = true },
                { name = "Corvo", class = "ROGUE" }, { name = "Dellia", class = "HUNTER" }, { name = "Evren", class = "WARLOCK" } }
            local a = RW.Drop({ name = "Robe of Volatile Power", link = "|cffa335ee|Hitem:19145|h[Robe of Volatile Power]|h|r", quality = 4, players = five })
            local b = RW.Drop({ name = "Band of Accuria", link = "|cffa335ee|Hitem:17063|h[Band of Accuria]|h|r", quality = 4, players = five })
            local c = RW.Drop({ name = "Cloak of Concentrated Hatred", link = "|cff0070dd|Hitem:19378|h[Cloak of Concentrated Hatred]|h|r", quality = 3, players = five })
            stub.RunTimers()
            local St = stub.skins.RollStack
            St.Layout()
            for _, card in ipairs(St.Cards()) do
                if card.drop and card.drop.rollID == b then card.buttons.greed:Click() end
            end
            RW.Pick(b, "Ashka", "need"); RW.Pick(b, "Corvo", "greed"); RW.Roll(b, "Ashka", 63)
            RW.Pick(c, "Dellia", "pass"); RW.Pick(c, "Corvo", "greed")
            RW.Pick(a, "Ashka", "need"); RW.Pick(a, "Brynn", "need"); RW.Pick(a, "Corvo", "greed")
            RW.Pick(a, "Dellia", "greed"); RW.Pick(a, "Evren", "pass")
            RW.Roll(a, "Ashka", 94); RW.Roll(a, "Brynn", 71); RW.Roll(a, "Corvo", 55); RW.Roll(a, "Dellia", 22)
            RW.Win(a, "Ashka")
            stub.RunTimers()
            St.Layout()
            stub.RunTimers()
            return St.frame
        end },
    cdm = { about = "the Cooldown Manager layout editor with a spell's card [look|show|chain|panel]", open = function(DUI, tab)
        local AB = stub.actionbars
        local D, Ed = AB.CdmData, AB.CdmEditor
        Ed.Open(DUI.DB.SpecGroup())
        local set = D.Current()
        D.AddChain(set, { 11, 12, 13 }, "icon", -60, -100)
        -- "panel": the group's background on, its rows on the Group tab.
        if tab == "panel" then
            D.SetChainValue(set, 11, "panel", true)
            D.SetChainValue(set, 11, "panelBorderColor", "custom")
            D.SetChainValue(set, 11, "panelBorderCustom", { 0.9, 0.5, 0.2 })
            D.SetChainValue(set, 11, "panelGlow", "soft")
            tab = "chain"
        end
        Ed.Select(12)
        if tab then AB.CdmCard.SetTab(tab) end
        return _G.DaylightUICdmEditor
    end },
    retailcdmmenu = { about = "retail: the cooldown layout editor's menu, each spec with its own layouts", game = "retail", world = "retailworld",
        without = { "bags", "quests", "auctionhouse" },
        before = function(RW)
            RW.Player({ class = "DEATHKNIGHT", spec = 1 }) RW.Resources({ runes = {} })
            require("cdmworld").Install({ with = 48707, known = { 48707 }, showAll = true })
        end, open = function()
            local AB = stub.actionbars
            local D, Ed = AB.CdmData, AB.CdmEditor
            Ed.Open()
            for g, names in ipairs({ { "Raid", "Keys" }, { "Raid" }, { "Raid", "PvP" } }) do
                for _, n in ipairs(names) do D.Assign(g, D.NewProfile(n, nil, nil, g)) end
            end
            Ed.Draw()
            Ed.LayoutMenu(Ed.PillButton("set"))
            stub.RunTimers()
            return _G.DaylightUICdmEditor
        end },
    glows = { about = "the Cooldown Manager's glow signals at rest: proc, usable, ready, buff up, recast, missing, the ring, and a proc on a bar", open = function(DUI)
        local W, Fx = DUI.Widgets, stub.actionbars.CdmEffects
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetSize(520, 150)
        box:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        local function item(x, y, w, h)
            local f = CreateFrame("Frame", nil, box)
            f:SetSize(w, h)
            f:SetPoint("TOPLEFT", box, "TOPLEFT", x, y)
            local t = f:CreateTexture(nil, "ARTWORK")
            t:SetAllPoints(f)
            t:SetColorTexture(0.22, 0.25, 0.30, 1)
            return f
        end
        local x = 20
        for _, key in ipairs({ "bracket", "tap", "ripple", "band", "chase", "dash" }) do
            local f = item(x, -24, 40, 40)
            W.GlowAround({}, true, { style = key, frame = f, parent = f, layer = "OVERLAY", sub = 7 })
            x = x + 70
        end
        Fx.SetGlow(item(x, -24, 40, 40), true)
        local bar = item(20, -100, 200, 20)
        W.GlowAround({}, true, { style = "bracket", frame = bar, parent = bar, layer = "OVERLAY", sub = 7 })
        local ring = item(280, -100, 200, 20)
        Fx.SetGlow(ring, true)
        return box
    end },
    unlockbar = { about = "unlock mode's bar at the top of the screen (Lock, snaps, Areas, Cooldown Manager, Hide)", open = function(DUI)
        DUI.Movers.Unlock()
        stub.RunTimers()
        return DUI.Movers.LockButton().bar
    end },
    platepower = { about = "the nameplates' Health & Names page with the power bar on, zoomed in [friendly: the Friendly page]", open = function(DUI, which)
        DUI:Set("Nameplates", "power", true)
        DUI:Set("Nameplates", "friendly.enabled", true)
        DUI:Set("Nameplates", "friendly.power", true)
        stub.RunTimers()
        stub.nameplates.Sample.zoom = 3     -- big enough to judge a 4 px bar
        DUI.OptionsPanel.Show(which == "friendly" and "Nameplates.friendly" or "Nameplates.bars")
        return _G.DaylightUIOptions
    end },
    plateresource = { about = "retail: the nameplates' Target page, a class's points on the plate, zoomed in [CLASS,spec,above|below]",
      game = "retail", world = "retailworld", without = { "actionbars", "bags", "quests", "auctionhouse" },
      before = function(RW, arg)
        local class, spec = (arg or ""):match("^(%u*),?(%d*)")
        class = class ~= "" and class or "PALADIN"
        stub.units = stub.units or {}
        stub.units.player = { name = "Tester", class = class, isPlayer = true, level = 80, health = 820, maxHealth = 1000, reaction = 5 }
        RW.Player({ class = class, spec = tonumber(spec) or 3 })
        RW.Resources()
      end,
      open = function(DUI, arg)
        DUI:Set("Nameplates", "comboPosition", (arg or ""):find("above") and "above" or "below")
        stub.RunTimers()
        stub.nameplates.Sample.zoom = 2
        DUI.OptionsPanel.Show("Nameplates.target")
        return _G.DaylightUIOptions
    end },
    platecast = { about = "the nameplates' Cast Bar page, zoomed in [custom: the spell name centered and big, the time on the left as left / total]", open = function(DUI, which)
        if which == "custom" then
            DUI:Set("Nameplates", "castSpell.pos", "center")
            DUI:Set("Nameplates", "castSpell.size", 13)
            DUI:Set("Nameplates", "castSpell.color", { 1, 0.85, 0.5 })
            DUI:Set("Nameplates", "castTime.pos", "left")
            DUI:Set("Nameplates", "castTime.format", "total")
        end
        stub.RunTimers()
        stub.nameplates.Sample.zoom = 2
        DUI.OptionsPanel.Show("Nameplates.cast")
        return _G.DaylightUIOptions
    end },
    keys2 = { about = "Bind keys (Quick Keybind) with the Key 1 / Key 2 chips on Key 2, buttons with one and two keys", open = function(DUI)
        stub.bindings = { ACTIONBUTTON1 = { "1", "Q" }, ACTIONBUTTON2 = { "2" }, ACTIONBUTTON3 = { "SHIFT-3", "BUTTON4" },
                          ACTIONBUTTON4 = { "CTRL-SHIFT-F12", "ALT-SHIFT-MOUSEWHEELUP" } }
        local ns = DUI:GetModule("ActionBars").ns
        local q = _G.QuickKeybindFrame or CreateFrame("Frame", "QuickKeybindFrame", UIParent)
        q:SetSize(500, 120)
        q:ClearAllPoints()
        q:SetPoint("TOP", UIParent, "TOP", 0, -120)
        stub.slots = stub.slots or {}
        for i = 1, 6 do stub.slots[i] = { texture = 135808 + i } end
        for i = 1, 6 do stub.FireEvent("ACTIONBAR_SLOT_CHANGED", i) end
        stub.FireEvent("UPDATE_BINDINGS")
        ns.Keys.QuickMode(true)
        ns.Keys.PickSlot(2)
        ns.Keys.Say(DUI.L["%s was taken from %s."]:format("SHIFT-2", "Action Bar 2 Button 2"))
        stub.RunTimers()
        local box = CreateFrame("Frame", nil, UIParent)
        local bar = ns.Bars.holders.main
        box:SetPoint("TOP", ns.Keys.strip, "TOP", 0, 20)
        box:SetPoint("LEFT", bar, "LEFT", -20, 0)
        box:SetPoint("RIGHT", bar, "RIGHT", 20, 0)
        box:SetPoint("BOTTOM", bar, "BOTTOM", 0, -20)
        bar:ClearAllPoints()
        bar:SetPoint("TOP", ns.Keys.strip, "BOTTOM", 0, -40)
        return box
    end },
    platethreat = { about ="the nameplates' Threat page, threat on, zoomed in [a chip: offtank|lost|warn|aggro, default offtank]", open = function(DUI, view)
        DUI:Set("Nameplates", "threat", true)
        stub.RunTimers()
        stub.nameplates.Sample.zoom = 2
        stub.nameplates.Sample.threatView = view or "offtank"
        DUI.OptionsPanel.Show("Nameplates.threat")
        return _G.DaylightUIOptions
    end },
    plateclass = { about ="the nameplates' Friendly page with the class icon by the name, zoomed in [after|above: that side of the name] [bar: with the health bar]", open = function(DUI, how)
        DUI:Set("Nameplates", "friendly.classIcon", (how == "after" or how == "above") and how or "before")
        DUI:Set("Nameplates", "friendly.enabled", how == "bar")
        stub.RunTimers()
        stub.nameplates.Sample.zoom = 3
        DUI.OptionsPanel.Show("Nameplates.friendly")
        stub.RunTimers()
        return _G.DaylightUIOptions
    end },
    platecircle = { about = "the nameplates' Target page with the outline light on, zoomed in [a style: comet|breathe|twinkle|shine]", open = function(DUI, style)
        DUI:Set("Nameplates", "targetLight", style or "circle")
        stub.RunTimers()
        stub.nameplates.Sample.zoom = 3
        DUI.OptionsPanel.Show("Nameplates.target")
        stub.RunTimers()
        local d = DUI.Motion.Driver()
        for _ = 1, 6 do if d then stub.RunOnUpdate(d, 0.1) end end
        local f = EnumerateFrames()
        while f do
            if f:IsVisible() and f.GetScript and f:GetScript("OnUpdate") then stub.RunOnUpdate(f, 0.35) end
            f = EnumerateFrames(f)
        end
        return _G.DaylightUIOptions
    end },
    tour = { about = "the tour's card on a stop [ask: the question after setup] [meter|datatexts|buffs|unlock|options]", open = function(DUI, stop)
        DUI.Installer.Mark("installed")
        DUI.Installer.MarkSeen()
        if stop == "ask" then
            DUI.DB.Character().tourOffer = true
            DUI.Tour.Offer()
            return
        end
        DUI.Tour.Start()
        stub.RunTimers()
        for _ = 1, 8 do
            if not stop or DUI.Tour.StepId() == stop then break end
            DUI.Tour.Next()
            stub.RunTimers()
        end
    end },
    options = { about = "the options window [page id[:tab[:meter window id]]]", open = function(DUI, page)
        local id, tab, pick = string.match(page or "", "^([^:]*):?([^:]*):?(.*)$")
        if pick ~= "" and id == "InfoPanel.meter" then DUI:GetModule("InfoPanel").ns.MeterOptions.Pick(pick) end
        DUI.OptionsPanel.Show(id ~= "" and id or page)
        if tab ~= "" then DUI.OptionsPanel.SetTab(tab) end
        return _G.DaylightUIOptions
    end },
    ["options-rail"] = { about = "the options rail: Chat installed but off (its dot off), Unit frames unfolded on Raid 10, the list long enough for More below [scrolled: to the end, Chat's dot and More above]",
        without = { "chat" }, before = function() stub.installedAddOns.DaylightUI_Chat = true end,
        open = function(DUI, how)
        local P = DUI.OptionsPanel
        P.Show("UnitFrames.raid")
        if how == "scrolled" then P.Nav().railScroll.bar.To(9999, false) end
        stub.RunTimers()
        local d = DUI.Motion.Driver()
        for _ = 1, 30 do if d then stub.RunOnUpdate(d, 0.05) end end
        return _G.DaylightUIOptions
    end },
    ["options-search"] = { about = "search results for \"border\": a card per page under Group › Page, card names over their rows, 5 rows a page with a count of the rest [open: Action bars' page shows all]",
        open = function(DUI, how)
        local P = DUI.OptionsPanel
        P.ShowResults("border")
        if how == "open" then P.Results().Open("ActionBars.bars") end
        stub.RunTimers()
        local d = DUI.Motion.Driver()
        for _ = 1, 30 do if d then stub.RunOnUpdate(d, 0.05) end end
        return _G.DaylightUIOptions
    end },
    ["options-home"] = { about = "the options window's Home, settled [list: \"party\" typed, the list open] [small: 860 x 560 at scale 0.7]",
        open = function(DUI, how)
        local P = DUI.OptionsPanel
        if how == "small" then P.SetScale(0.7); P.Resize(860, 560) end
        P.Show("home")
        stub.RunTimers()
        local d = DUI.Motion.Driver()
        for _ = 1, 40 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end end
        if how == "list" then
            local home = DUI.OptionsHome.Current()
            home.Focus()
            home.line:SetText("party")
            for _ = 1, 10 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end end
        end
        return _G.DaylightUIOptions
    end },
    -- Settles only 0.55 s after opening: the opening caught mid-way.
    ["options-home-mid"] = { about = "the options window's Home 0.55 s into its opening", settle = 0.55,
        open = function(DUI)
        DUI.OptionsPanel.Show("home")
        return _G.DaylightUIOptions
    end },
    ["options-page"] = { about = "a plain page, its cards in columns: Chat, tab Messages, Chat bubbles switched off (closed to its title line) [panel: tab Panel]",
        open = function(DUI, how)
        local P = DUI.OptionsPanel
        DUI:Set("Chat", "bubbles", false)
        P.Show("Chat.chat")
        P.SetTab(how == "panel" and "Panel" or "Messages")
        stub.RunTimers()
        for _ = 1, 40 do
            for _, d in ipairs({ DUI.Motion.Driver() or false, DUI.Win.Feel.Driver() or false }) do
                if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end
            end
        end
        return _G.DaylightUIOptions
    end },
    ["options-bars"] = { about = "Action bars > Bars: every bar listed with its switch, Action Bar 2 picked, its name strip over Shape, When it shows, Paging; Action Bar 5's row hovered [wide: 1700 x 900; small: 860 x 560 at scale 0.7]",
        open = function(DUI, how)
        local P = DUI.OptionsPanel
        if how == "wide" then P.Resize(1700, 900) elseif how == "small" then P.SetScale(0.7); P.Resize(860, 560) end
        DUI:Set("ActionBars", "bars.bar5.visible", "hidden")
        DUI:Set("ActionBars", "bars.bar6.visible", "hidden")
        DUI:Set("ActionBars", "bars.bar7.visible", "hidden")
        DUI:Set("ActionBars", "bars.bar8.visible", "hidden")
        P.Show("ActionBars.barlayout")
        local function settle()
            stub.RunTimers()
            for _ = 1, 40 do
                for _, d in ipairs({ DUI.Motion.Driver() or false, DUI.Win.Feel.Driver() or false }) do
                    if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end
                end
                stub.RunTimers()
            end
        end
        settle()
        local list = P.PageFrame().cards[1]
        for _, row in ipairs(list.rows) do
            if row.item.choice == "bar2" then row.bar.name:Click() end
        end
        settle()
        for _, row in ipairs(list.rows) do
            if row.item.choice == "bar5" then row.bar.name.Enter() end
        end
        settle()
        return _G.DaylightUIOptions
    end },
    ["options-supporters"] = { about = "the Supporters page: podium, Monthly supporters, Top 10, Also supporting, Ko-fi [wide: 1700 x 900; small: 860 x 560]",
        open = function(DUI, how)
        local P = DUI.OptionsPanel
        if how == "wide" then P.Resize(1700, 900) elseif how == "small" then P.Resize(860, 560) end
        P.Show("donators")
        stub.RunTimers()
        local d = DUI.Motion.Driver()
        for _ = 1, 40 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end end
        return _G.DaylightUIOptions
    end },
    ["options-news"] = { about = "the What's new page: the newest version open with its tagged lines, older ones folded [wide: 1700 x 900; small: 860 x 560]",
        open = function(DUI, how)
        local P = DUI.OptionsPanel
        if how == "wide" then P.Resize(1700, 900) elseif how == "small" then P.Resize(860, 560) end
        P.Show("patchnotes")
        stub.RunTimers()
        local d = DUI.Motion.Driver()
        for _ = 1, 40 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end end
        return _G.DaylightUIOptions
    end },
    fadegroups = { about = "General > Fade with two fade groups, Bars picked [empty: no groups]", open = function(DUI, how)
        local F = DUI.Fade
        if how ~= "empty" then
            local frames = F.NewGroup("My frames")
            F.JoinGroup(frames, "UnitFrames:player.fade")
            F.JoinGroup(frames, "UnitFrames:target.fade")
            F.SetGroupField(frames, "mode", "combat")
            local bars = F.NewGroup("Bars")
            F.JoinGroup(bars, "ActionBars:bars.main.fade")
            F.JoinGroup(bars, "ActionBars:bars.bar2.fade")
            F.JoinGroup(bars, "ActionBars:bars.pet.fade")
            F.SetGroupField(bars, "mode", "ooc")
            F.PickGroup(bars)
        end
        DUI.OptionsPanel.Show("fade")
        stub.RunTimers()
        local d = DUI.Motion.Driver()
        for _ = 1, 30 do if d then stub.RunOnUpdate(d, 0.05) end end
        return _G.DaylightUIOptions
    end },
    hekili = { about = "Hekili's Classic row and Timeline in the action bar look (a fake Hekili)", world = "hekiliworld",
        before = function(HW) HW.Install({ main = "classic", tl = "timeline" }) end, open = function(_, _, HW)
        local s = require("stub")
        local main, tl = _G.HekiliDisplaymain, _G.HekiliDisplaytl
        main:ClearAllPoints()
        main:SetPoint("BOTTOMLEFT", UIParent, "CENTER", -160, 20)
        tl:ClearAllPoints()
        tl:SetPoint("TOPLEFT", UIParent, "CENTER", -160, -20)
        local icons = { 132355, 132369, 132340, 136012, 132333 }
        for i, b in ipairs(main.Buttons) do b.Texture:SetTexture(icons[i]) end
        for i, b in ipairs(tl.Buttons) do b.Texture:SetTexture(icons[i]); b.Eta:SetText(i == 1 and "1.2" or i == 2 and "2.7" or "") end
        HW.Publish("tl", icons[1])
        s.RunTimers()
        local box = CreateFrame("Frame", nil, UIParent)
        box:SetPoint("TOPLEFT", main, "TOPLEFT", -20, 20)
        box:SetPoint("BOTTOMRIGHT", tl, "BOTTOMRIGHT", 20, -20)
        return box
    end },
    book = { about = "the spellbook [spells|talents] [fight: opened by P in a fight, its cast layer on]", world = "bookworld", before = function(BW)
        BW.world({})()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end, open = function(_, tab, BW)
        if tab == "fight" then
            require("stub").EnterCombat()
            BW.Key("P")
            return _G.DaylightUIBook
        end
        BW.Open(tab == "talents" and BW.TALENTS or BW.SPELLBOOK)
        return _G.DaylightUIBook
    end },
    retailtalents = { about = "retail: the talents page, a Death Knight's [page|choice|picker|staged|blank|low|spec|pvp|loadouts]", game = "retail", world = "talentworld",
        before = function(TW, arg)
            TW.world({ blank = arg == "blank", level = arg == "low" and 60 or arg == "blank" and 80 or nil,
                left = arg == "blank" and { 31, 30, 10 } or arg == "staged" and { 2, 2, 2 } or nil, hero = arg ~= "blank" })()
            require("retailworld").Resources({ runes = {} })
            DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
        end, open = function(_, arg)
            local BW = require("bookworld")
            stub.SetScreen(2560, 1440, 0.64)
            BW.Open(BW.TALENTS)
            for _ = 1, 5 do stub.RunTimers(); DaylightUI.Win.Followers.Tick() end
            local ns = stub.book
            if arg == "choice" then stub.MouseEnter(ns.Talents.page.trees[1].byNode[76064])
            elseif arg == "picker" then ns.Hero.Open()
            elseif arg == "spec" then
                C_Spell.GetSpellTexture = function() return 135846 end
                ns.Specs.Open(1)
            elseif arg == "pvp" then ns.PvpTalents.Open(3)
            elseif arg == "loadouts" then
                for _, n in ipairs({ "Raid", "Keys", "Delves" }) do require("talentworld").Loadout(n) end
                ns.Loadouts.Menu(ns.Talents.page.builds)
            elseif arg == "staged" then
                C_Traits.PurchaseRank(require("talentworld").CONFIG, 76037)
                C_Traits.RefundRank(require("talentworld").CONFIG, 76112)
            end
            stub.RunTimers()
            return _G.DaylightUIBook
        end },
    retailspells = { about = "retail: the spellbook, a Frost Death Knight's [page|scrolled|assist|group|left]", game = "retail", world = "spellworld",
        before = function(SW)
            SW.world({})()
            require("retailworld").Resources({ runes = {} })
            DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
        end, open = function(_, arg, SW)
            local BW = require("bookworld")
            stub.SetScreen(2560, 1440, 0.64)
            SW.glyphs[49143], SW.locked[49576], SW.assistOnBar = true, true, arg == "assist"
            BW.Open(BW.SPELLBOOK)
            for _ = 1, 5 do stub.RunTimers(); DaylightUI.Win.Followers.Tick() end
            local ns = stub.book
            if arg == "scrolled" then ns.Spells.page.stack:ScrollTo(400) end
            if arg == "assist" then ns.RetailSpells.Hover({ assist = true }) end
            if arg == "group" or arg == "left" then
                -- A mage's worth of spells in the tray; "left": the group in the last column.
                local g = SW.GROUPS[SW.PATH].spells
                for i = 1, arg == "group" and 9 or 3 do g[#g + 1] = { spellID = 700000 + i, name = "Path " .. i, icon = 1002596 } end
                if arg == "left" then table.remove(SW.book[1].items, 1) end
                ns.Spells.Fill(ns.Spells.page)
                for _, b in ipairs(ns.Spells.Cells()) do if b.cell.flyout then ns.Groups.Open(b); break end end
                for _ = 1, 15 do stub.RunTimers(); local d = DaylightUI.Motion.Driver(); if d then stub.RunOnUpdate(d, 1 / 30) end end
            end
            stub.RunTimers()
            return _G.DaylightUIBook
        end },
    ["inspect-stats"] = { about = "the inspect window on a geared rogue with their stats beside it [hidden: the panel off]", world = "inspectworld",
        before = function(IW)
            local CW = require("charworld")
            local function it(name, q, stats, set, equip) return CW.item(name, { quality = q, level = 71, stats = stats, set = set, equip = equip }) end
            local CRIT, HIT = "Improves your chance to get a critical strike by 1%.", "Improves your chance to hit by 1%."
            IW.world({ stats = true, itemLevel = { target = 70.6 },
                units = {
                    player = { name = "Daylight", class = "WARRIOR", level = 60, isPlayer = true, guid = "Player-1" },
                    target = { name = "Shadowstep", class = "ROGUE", level = 60, isPlayer = true, guid = "Player-2" },
                },
                sets = { [181] = { name = "Nightslayer Armor", items = { 1, 2, 3, 4, 5, 6, 7, 8 } },
                    [143] = { name = "Devilsaur Armor", items = { 1, 2 } } },
                char = { items = { Head = CW.item("Lionheart Helm", { quality = 4, stats = { ITEM_MOD_STRENGTH_SHORT = 18,
                    ITEM_MOD_STAMINA_SHORT = 31, RESISTANCE0_NAME = 565 }, equip = { HIT, CRIT } }) } },
                gear = { target = {
                    [1] = it("Nightslayer Cover", 4, { ITEM_MOD_AGILITY_SHORT = 20, ITEM_MOD_STAMINA_SHORT = 18, RESISTANCE0_NAME = 148 }, 181),
                    [2] = it("Mark of Fordring", 3, { ITEM_MOD_ATTACK_POWER_SHORT = 26 }, nil, { "Improves your chance to get a critical strike by 1.0%." }),
                    [3] = it("Nightslayer Shoulder Pads", 4, { ITEM_MOD_AGILITY_SHORT = 18, ITEM_MOD_STAMINA_SHORT = 13, RESISTANCE0_NAME = 136 }, 181),
                    [5] = it("Nightslayer Chestpiece", 4, { ITEM_MOD_AGILITY_SHORT = 20, ITEM_MOD_STAMINA_SHORT = 17, RESISTANCE0_NAME = 200 }, 181),
                    [6] = it("Nightslayer Belt", 4, { ITEM_MOD_AGILITY_SHORT = 17, ITEM_MOD_STAMINA_SHORT = 10, RESISTANCE0_NAME = 105 }, 181),
                    [7] = it("Devilsaur Leggings", 3, { ITEM_MOD_STAMINA_SHORT = 12, ITEM_MOD_ATTACK_POWER_SHORT = 46, RESISTANCE0_NAME = 152 }, 143, { CRIT }),
                    [8] = it("Nightslayer Boots", 4, { ITEM_MOD_AGILITY_SHORT = 13, ITEM_MOD_STAMINA_SHORT = 18, RESISTANCE0_NAME = 120 }, 181),
                    [10] = it("Devilsaur Gauntlets", 3, { ITEM_MOD_STAMINA_SHORT = 9, ITEM_MOD_ATTACK_POWER_SHORT = 28, RESISTANCE0_NAME = 103 }, 143, { CRIT }),
                    [11] = it("Blackstone Ring", 3, { ITEM_MOD_STAMINA_SHORT = 6, ITEM_MOD_ATTACK_POWER_SHORT = 20 }, nil, { HIT }),
                    [12] = it("Cutthroat's Signet", 3, { ITEM_MOD_AGILITY_SHORT = 14, ITEM_MOD_STAMINA_SHORT = 8 }, nil, { HIT }),
                    [16] = it("Core Hound Tooth", 4, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 51, ITEM_MOD_ATTACK_POWER_SHORT = 20 }, nil, { CRIT }),
                } } })()
            local key = "Daylight-" .. tostring(GetRealmName and GetRealmName() or "")
            DaylightUIDB.characters = { [key] = { install = "installed" } }
        end, open = function(_, arg, IW)
            local stub = require("stub")
            if arg == "hidden" then DaylightUI:Set("Inspect", "stats", false) end
            IW.Inspect("target")
            for _ = 1, 40 do
                stub.RunTimers()
                DaylightUI.Win.Followers.Tick()
                local d = DaylightUI.Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DaylightUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
            local f = _G.DaylightUIInspect
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", -120, 0)
            -- Crop to the window and the panel beside it.
            local box = CreateFrame("Frame", nil, UIParent)
            box:SetPoint("TOPLEFT", f, "TOPLEFT")
            box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 236, 0)
            return box
        end },
    craft = { about = "the profession window on Tailoring", world = "craftworld", before = function(PW)
        PW.world({})()
    end, open = function(_, _, PW)
        PW.Open(197)
        for _ = 1, 20 do
            require("stub").RunTimers()
            DaylightUI.Win.Followers.Tick()
            local d = DaylightUI.Win.Feel.Driver()
            if d then require("stub").RunOnUpdate(d, 1 / 30) end
            local m = DaylightUI.Motion.Driver()
            if m then require("stub").RunOnUpdate(m, 1 / 30) end
        end
        return _G.DaylightUICraft
    end },
    character = { about = "the character window [the game's page: ReputationFrame, SkillFrame...]", character = true,
        world = "charworld", before = function(CW)
        CW.world({ factions = {
            CW.faction("Alliance", 0, 0, 0, 0, { isHeader = true }),
            CW.faction("Stormwind", 5, 3000, 3000, 9000, { isChild = true }),
            CW.faction("Ironforge", 6, 9000, 9000, 21000, { isChild = true }),
        } })()
        local key = "Daylight-" .. tostring(GetRealmName and GetRealmName() or "")   -- charworld's player
        _G.DaylightUIDB = { characters = { [key] = { install = "installed" } } }
    end, open = function(DUI, page)
        ToggleCharacter(page or "PaperDollFrame")
        stub.character.Follow.Tick()
        stub.RunTimers()
        local w = stub.character.window
        w:ClearAllPoints()   -- it hangs from the parked game window, which has no place here
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        return w
    end },
    tracker = { about = "the quest tracker with three quests, one in your party [voice: Spoken on, Play buttons] [scrolled: a long list scrolled down, the header pinned]", world = "questworld",
        before = function(QW)
            if arg[2] == "scrolled" then
                local qs = {}
                for i = 1, 12 do
                    qs[i] = QW.quest(i, "The Threat Within, part " .. i, { objs = { { text = "3/8 Abrecaminos Bosque Negro", have = 3, need = 8 } } })
                end
                QW.world({ quests = qs })()
                return
            end
            QW.world({ partySize = 2, quests = {
                QW.quest(1, "Westfall Stew", { objs = { { text = "4/5 Stringy Vulture Meat", have = 4, need = 5 },
                    { text = "3/6 Goretusk Snout", have = 3, need = 6 } } }),
                QW.quest(2, "The Defias Brotherhood", { onParty = { "party1" } }),
                QW.quest(3, "Red Leather Bandanas", { elite = true, objs = { { text = "2/15 Red Leather Bandana", have = 2, need = 15 } } }),
            } })()
            if arg[2] == "voice" then
                _G.Spoken = { RegisterCallback = function() end }
                _G.VoiceOver = { QuestOverlayUI = { ShowsTrackerButton = function(_, id) return id ~= 3 end,
                    BindPlayButton = function() end, FollowQueue = function(b) b:SetState(b.questID == 2 and "stop" or "play") end } }
            end
        end, open = function(DUI)
            for _ = 1, 10 do stub.RunTimers() end
            if arg[2] == "scrolled" then
                DUI:Set("Quests", "maxHeight", 260)
                for _ = 1, 5 do stub.RunTimers() end
                local Tr = stub.quests and stub.quests.Tracker
                if Tr and Tr.view then
                    Tr.view:GetScript("OnMouseWheel")(Tr.view, -2)
                    local d = DUI.Motion.Driver()
                    for _ = 1, 40 do if d then stub.RunOnUpdate(d, 1 / 60) end end
                    function Tr.view:IsMouseOver() return true end
                    Tr.Hovered()
                    for _ = 1, 40 do if d then stub.RunOnUpdate(d, 1 / 60) end end
                end
            end
            return _G.DaylightUIQuestTracker
        end },
    retailtracker = { about = "retail: the quest tracker in a key [key|dungeon|delve|world]", game = "retail", world = "scenarioworld",
        before = function(SW)
            local QW = require("questworld")
            local quests = { QW.quest(1, "Westfall Stew", { objs = { { text = "4/5 Stringy Vulture Meat", have = 4, need = 5 } } }),
                QW.quest(2, "The War Within", { objs = { { text = "0/1 Speak with Khadgar", have = 0, need = 1 } } }) }
            local spec = { quests = quests, campaign = { [2] = true } }
            local a = arg[2] or "key"
            if a == "delve" then spec.scenario = SW.delve()
            elseif a == "world" then
                spec.tasks = { [10] = { name = "Rat Race", world = true, watched = true, minutes = 90, objs = { { text = "3/5 Rats caught", have = 3, need = 5 } } },
                    [11] = { name = "Hold the Line", inArea = true, objs = { { text = "Defend the gate", type = "progressbar" } } } }
                spec.recipes, spec.bags, spec.appearances, spec.activities = { 900 }, { [11] = 3 }, { 60 }, { 70 }
            else
                spec.instance, spec.scenario = "Windrunner Spire", SW.dungeon(a == "key")
                if a == "key" then spec.key = SW.KEY end
                spec.scenario.bonus = { { criteria = { { text = "Magister Kalendris defeated", need = 1 } } },
                    { criteria = { { text = "Illyanna Ravenoak defeated", need = 1 } } } }
            end
            SW.world(spec)()
        end, open = function(DUI)
            stub.FireEvent("PLAYER_ENTERING_WORLD")
            for _ = 1, 10 do stub.RunTimers() end
            DUI:Set("Quests", "maxHeight", 600)
            for _ = 1, 5 do stub.RunTimers() end
            local d = DUI.Motion.Driver()
            for _ = 1, 60 do if d then stub.RunOnUpdate(d, 1 / 30) end end
            -- The list grows past its frame's first height, so the picture is cropped to its own box.
            local box = CreateFrame("Frame", nil, UIParent)
            box:SetPoint("TOPLEFT", _G.DaylightUIQuestTracker, "TOPLEFT", 0, 0)
            box:SetSize(320, 620)
            return box
        end },
    social = { about = "the social window [tab number] [fof: a friend's friends] [pick: Invite's menu of characters]", world = "socialworld", before = function(SW)
        local roster = SW.Roster()
        roster[2][7] = { duty = "MAINTANK" }
        roster[12][7] = { duty = "MAINASSIST" }
        local friends = SW.Friends()
        friends[1].gameAccounts = { { gameAccountID = 777, clientProgram = "WoW", isOnline = true, wowProjectID = WOW_PROJECT_ID,
            characterName = "Wren Haddock", classFilename = "ROGUE", characterLevel = 33, areaName = "Ironforge", raceName = "Gnome",
            playerGuid = "Player-1-Wren" }, { gameAccountID = 778, clientProgram = "Fen", isOnline = true, richPresence = "Diablo IV" } }
        SW.world({ raid = roster, friends = friends, bosses = { { "Azuregos", 86400 } },
            fof = { [1] = { { 501, "Bramble#2231", false }, { 502, "Jonno", true }, { 503, "Quill#4417", false },
                { 504, "Sable#8812", false }, { 505, "Wynn#1093", false } } } })()
        SW.state.saved[2][5] = { expired = true }
    end, open = function(_, tab, SW)
        local Win = DaylightUI.Win
        local function settle()
            for _ = 1, 30 do
                stub.RunTimers()
                Win.Followers.Tick()
                local d = Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DaylightUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
        end
        -- The game's frame has no spot in the fake game, and ours opens on it.
        _G.SocialUIFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
        SW.Toggle(tonumber(tab))
        settle()
        local F = DaylightUI.Social.Friends
        local mara
        for _, f in ipairs(F.list or {}) do if f.account == "Mara" then mara = f end end
        if tab == "fof" and mara then
            stub.Key(function() F.ShowFriendsOf(mara) end)
            settle()
            F.fof.requested[504] = true
            F.RenderFriendsOf()
        elseif tab == "pick" and mara then
            stub.Key(function() F.ShowFriendsOf(mara) end)
            settle()
            F.HideFriendsOf()
            settle()
            local d = F.page.detail
            stub.Key(function() d.buttons[1]:Click() end)
        end
        settle()
        return _G.DaylightUISocial
    end },
    lfgretail = { about = "retail: the group finder window [page id: dungeons, find:2, group, keys... | pick | find | filters | raidgroups | raid | form | formsmall | formwhy | formlist | mine | minesmall | mineover | minerio | findrio | raidrio | scenarios | deserter | locked | badges | plunder | remix | pvp | pvppick | pvpclosed | rated | ratedteam | ratedoff | ratednew | pvpsmall | ratedsmall | training | trainingpick | whispers | whispersnone | who | whosmall | mplus | mplussmall | mplusseason]",
      game = "retail", world = "lfgretail", without = { "module", "actionbars", "infopanel", "chat", "quests", "bags", "buffs" }, before = function(LR, arg)
        if arg == "find" or arg == "filters" or arg == "raidgroups" or arg == "findrio" or arg == "raidrio" then return require("lfgfind").Sample()() end
        if arg and arg:find("^form") then return require("lfgfind").FormSample()() end
        if arg and arg:find("^mine") then return require("lfgfind").MineSample(arg)() end
        LR.world({ plunder = arg ~= nil and arg:find("^plunder") ~= nil, event = require("lfgplunder").Sample(arg), keys = require("lfgkeys").Sample(arg), scenarios = arg == "scenarios", remix = arg == "remix", level = arg == "locked" and 20 or 90,
            locked = arg == "locked" and { lfr = "Requires level 80.", rated = "Requires level 90.", training = "Requires level 30." } or nil,
            pvp = require("lfgpvp").Sample(arg), queue = ({
                dungeons = { short = { [2747] = { { tank = true, items = { { "Bonus bag for tanks", 1, 1, "item", 9, 4 } } } } }, pays = { [2747] = { 2, true } }, best = 2747 },
                pick = { ticked = { [3192] = true, [3105] = true, [3109] = true, [3052] = true }, roleLocks = { [3109] = { [1] = { {} } } } },
                deserter = { deserter = GetTime() + 1500 },
                raid = { rf = { [3302] = GetTime() - 700, [3303] = GetTime() - 185 }, bestRaid = 3302, locks = { [3304] = { { 1, 4, 273, 250 } } },
                    raids = { 3301, 3302, 3303, 3304, 3310 }, affix = { [2910] = { "Interface\\Icons\\INV_Misc_Coin_17", "A season's affix." } },
                    rewards = { [3302] = { money = 0, xp = 0, { "Season currency", 463446, 10, "currency", 3008, 3 } } },
                    bosses = { [3301] = { { "Nek'zali", true }, { "Entombed Sentinels", true } }, [3302] = { { "The Lost Explorers", true }, { "Vashnik the Malignant" } },
                        [3303] = { { "Sszorak" }, { "The Twin Fangs" } }, [3304] = { { "The Coiled Altar" }, { "Ula'tek" } }, [3310] = { { "The Tidecaller" } } } },
            })[arg] })()
      end, open = function(DUI, arg, LR)
        local R = DUI.Lfg.Retail
        if arg == "find" or arg == "filters" or arg == "raidgroups" or arg == "findrio" or arg == "raidrio" then return require("lfgfind").Show(DUI, arg) end
        if arg and arg:find("^form") then return require("lfgfind").ShowForm(DUI, arg) end
        if arg and arg:find("^mine") then return require("lfgfind").ShowMine(DUI, arg) end
        if arg == "badges" then
            local P = R.Pages
            P.dungeons = { badge = function() return { text = "4:12", ink = "GOOD", quiet = true } end }
            P.quick = { badge = function() return { text = "bonus", ink = "MONEY", icon = "Interface\\Icons\\INV_Shield_06" } end }
            P.rated = { badge = function() return { text = "1840" } end }
            P.find = { badge = function(id) return id == "find:2" and { text = "2", ink = "pop" } or nil end }
            P.group = { badge = function() return { text = "3 new", ink = "pop" } end }
            P.keys = { badge = function() return { text = "2541", color = { 0.64, 0.21, 0.93 } } end }
            P.whispers = { badge = function() return { text = "2", ink = "pop" } end }
        end
        local queue = arg == "dungeons" or arg == "pick" or arg == "deserter" or arg == "raid" or arg == "scenarios"
        R.page = (arg == "locked" or arg == "raid") and "raidfinder" or arg == "scenarios" and arg or queue and "dungeons" or arg and (arg == "group" or arg:find(":")) and arg or "find:2"
        LR.Key("finder")
        LR.Settle(30)
        if arg == "pick" then
            local b = R.frame.pages.dungeons.views.specific
            b:GetScript("OnClick")(b)
            LR.Settle(30)
        end
        if arg and (arg:find("^whispers") or arg:find("^who")) then
            local id = arg:find("^whispers") and "whispers" or "who"
            local TW = require("lfgtalk")
            local function say(...) TW.Say(...); stub.Advance(240) end
            if arg ~= "whispersnone" then
                say("Thessaly", "need a healer?", "Player-1-3"); TW.Say("Thessaly", "On my way", "Player-1-3", true); stub.Advance(480)
                say("Kordrak", "Inviting now", "Player-1-2")
                say("Vaelira", "Hey, can you tank instead? Our tank had to go and we have a 12 up right after this one.", "Player-1-1")
                TW.Say("Vaelira", "Sure, give me two minutes", "Player-1-1", true); TW.Say("Vaelira", "Nice, thank you!", "Player-1-1"); stub.Advance(120)
            end
            R.Groups.known[7] = { id = 7, leaderName = "Vaelira", title = "Altar of Fangs +12 chill" }
            stub.Key(function() R.rail.rows[id]:Click() end)
            LR.Settle(30)
            if arg:find("small$") then R.frame:SetSize(R.MIN_W, R.MIN_H); R.frame.goalW = R.MIN_W end
            local page = R.frame.pages[id]
            page:SetSize(R.frame:GetWidth() - DUI.Win.RAIL_INSET - DUI.Win.RAIL_W, R.frame:GetHeight() - DUI.Win.HEADER - 1)
            page.table.view:GetScript("OnSizeChanged")(page.table.view)
            page.card.body.scroll:SetSize(242, 300)
            page.card.body:ScrollTo(0)
            LR.Settle(60)
            return R.frame
        end
        local pvp = arg and (arg:find("^pvp") and "quick" or arg:find("^rated") and "rated" or arg:find("^training") and "training" or arg:find("^plunder") and "plunder" or arg:find("^mplus") and "keys")
        if pvp then
            -- The game fades the old title out by itself, which a picture can't show.
            DUI.Motion.Swap = function(fs, text) fs:SetText(text) end
            stub.Key(function() LR.Call("PVEFrame_ShowFrame", "PVPUIFrame"); R.rail.rows[pvp]:Click() end)
            LR.Settle(30)
            if arg:find("small$") then R.frame:SetSize(R.MIN_W, R.MIN_H); R.frame.goalW = R.MIN_W end
            local page = R.frame.pages[pvp]
            if pvp == "plunder" then page.under:SetSize(R.frame:GetWidth() - DUI.Win.RAIL_W - 290, 300) end
            if arg:find("pick$") then page.view = "pick"; page.mine.pick = arg == "pvppick" and 3 or 5001 end
            if pvp == "keys" then page.main:SetSize(R.frame:GetWidth() - DUI.Win.RAIL_W - 270 - 34, R.frame:GetHeight() - 89) end
            if arg == "ratedteam" then page.mine = "2v2" end
            if arg == "pvpclosed" then page.mine.modes = "epic" end
            page.Refill()
            LR.Settle(60)
        end
        if queue or pvp and pvp ~= "keys" then
            -- The fake game never runs OnSizeChanged, which sizes the list.
            local page = R.frame.pages[R.frame.current]
            page:SetSize(R.frame:GetWidth() - DUI.Win.RAIL_INSET - DUI.Win.RAIL_W, R.frame:GetHeight() - DUI.Win.HEADER - 1)
            page.table.view:GetScript("OnSizeChanged")(page.table.view)
        end
        return R.frame
    end },
    achievements = { about = "retail: the achievements window [category|guild|stats|compare|versusstats|search|feats] (none: the first page)",
      game = "retail", world = "achworld", without = { "module", "actionbars", "infopanel", "chat", "quests", "bags", "buffs", "auctionhouse" }, before = function(AW) AW.world(AW.Sample())() end, open = function(_, tab, AW)
        local Win, ns = DaylightUI.Win, DaylightUI.Achievements
        local function settle()
            for _ = 1, 40 do
                stub.RunTimers()
                Win.Followers.Tick()
                if ns.Scan.driver and ns.Scan.driver:IsShown() then stub.RunOnUpdate(ns.Scan.driver, 1 / 30) end
                for _, d in ipairs({ Win.Feel.Driver() or false, DaylightUI.Motion.Driver() or false }) do
                    if d then stub.RunOnUpdate(d, 1 / 30) end
                end
            end
        end
        if tab == "compare" or tab == "versusstats" then
            stub.units.target = { name = "Thessaly", class = "MAGE", player = true, exists = true, level = 80 }
            AW.Compare("target")
            settle()
            if tab == "compare" then ns.View.versus.Category(14922) else ns.Window.ShowTab("stats") end
        elseif tab == "guild" then AW.Link(5362)
        elseif tab == "stats" then AW.Stats()
        else
            AW.Key()
            settle()
            if tab == "category" then ns.View.mine.Go(4601)
            elseif tab == "feats" then ns.View.mine.Category(81)
            elseif tab == "search" then ns.View.mine.Typed("citadel") end
        end
        settle()
        -- The fake game gives no size to a frame held by its corners: the client's sizes, then a repaint.
        local f, V = ns.Window.frame, ns.Window.View()
        local p, w, h = V.page, ns.Window.W, ns.Window.H - Win.HEADER - 1
        p:SetSize(w, h)
        p.cats.stack.scroll:SetSize(204, h - 22)
        p.body:SetSize(w - ns.View.LEFT, h)
        if p.first then p.first:SetSize(w - ns.View.LEFT - 32, h - 14) end
        if p.list.view then p.list.view:SetSize(w - ns.View.LEFT - 32 - (p.detail and 312 or 0), h - 60) end
        if p.detail then p.detail.stack.scroll:SetSize(282, h - 70) end
        if V.first then V.first.days:SetSize(364, ns.Overview.DAYS_H) end
        V.Render(true)
        if tab == "category" then V.Go(4601) end
        f:ClearAllPoints(); f:SetPoint("TOP", UIParent, "TOP", 0, -20)   -- the client keeps it on the screen
        settle()
        return f
    end },
    socialretail = { about = "retail: the social window [game tab number: 1 friends, 6 allies, 3 quick join, 2 requests, 5 recruit, 4 raid | rewards | older | card | join | link | filter]",
      game = "retail", world = "socialworld", before = function()
        require("socialretail").world({ game = "retail" })()
    end, open = function(_, tab, SW)
        local Win, ns = DaylightUI.Win, DaylightUI.Social
        local function settle()
            for _ = 1, 30 do
                stub.RunTimers()
                Win.Followers.Tick()
                local d = Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DaylightUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
        end
        _G.SocialUIFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
        local raf = { rewards = true, older = true, card = true, link = true }
        SW.Toggle(raf[tab] and 5 or tab == "join" and 3 or tab == "filter" and 1 or tonumber(tab) or 1)
        settle()
        local R = ns.Recruit
        local press = tab == "rewards" and R.page.chips[1] or tab == "older" and R.page.chips[2] or tab == "card" and R.rows[1]
            or tab == "link" and R.page.add or tab == "filter" and ns.Friends.page.filter
        if press then stub.Key(function() press:Click() end) end
        if tab == "join" then stub.Key(function() ns.QuickJoin.Join(ns.QuickJoin.list[1]) end) end
        settle()
        return _G.DaylightUISocial
    end },
    guild = { about = "the guild window [roster|chat|news|info: the tab] [card: a member's card open] (left column: guild, two communities, a Battle.net group, an invitation)", world = "guildworld", before = function(GW)
        GW.world({ communities = true, voice = true,
            clubs = {
                { id = 501, name = "Deadmines Regulars", type = "Character", joined = 300, streams = { { id = 1, name = "General", type = 0, unread = true } } },
                { id = 502, name = "Stormwind Crafters", type = "Character", joined = 200, favorite = 50, streams = { { id = 1, name = "General", type = 0 } } },
                { id = 503, name = "Old Friends of Ashenvale", type = "BattleNet", joined = 400, streams = { { id = 1, name = "General", type = 0 } } },
            },
            invitations = { { id = 601, name = "Night Owls", type = "Character" } },
            motd = "Raid Thursday at eight. Bring fire resist gear and flasks; we start Molten Core on time.",
            info = "Discord: discord.gg/lanterns\nLoot by council. Raid nights Thursday and Sunday, 20:00 server time.\nNew members: say hi in guild chat and ask an officer for a rank.",
            log = { { "invite", "Aldric", "Corvin", nil, 0, 0, 3, 0 }, { "join", "Corvin", nil, nil, 0, 0, 3, 0 },
                { "promote", "Aldric", "Corvin", "Officer", 0, 0, 1, 2 }, { "demote", "Aldric", "Brannoc", "Member", 0, 0, 0, 5 },
                { "quit", "Taravast", nil, nil, 0, 0, 0, 1 } },
            news = {
                { isHeader = true, weekday = 2, day = 13, month = 10 },
                { newsType = 3, who = "Aldric", what = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r", id = 19019, isSticky = true },
                { newsType = 1, who = "Ysella", what = "Level 60", id = 6 },
                { newsType = 4, who = "Brannoc", what = "|cffa335ee|Hitem:12784::::::::60:::::|h[Arcanite Reaper]|h|r", id = 12784 },
                { isHeader = true, weekday = 1, day = 12, month = 10 },
                { newsType = 1, who = "Corvin", what = "Exalted with the Argent Dawn", id = 7 },
                { newsType = 7, who = "Aldric" },
            },
            guildStreams = { { id = 1, name = "Guild", type = 1, marker = (1700000000 - 400) * 1000000 }, { id = 2, name = "Officer", type = 2, unread = true } },
            chat = { [1] = {
                { who = "Aldric", text = "Raid at eight tomorrow, bring fire resist gear.", at = 1700000000 - 86400 - 600 },
                { who = "Brannoc", text = "Count me in.", at = 1700000000 - 86400 - 500 },
                { who = "Ysella", text = "Anyone up for Scholomance? Need a tank.", at = 1700000000 - 300 },
                { who = "Corvin", text = "I can tank in ten minutes, just finishing a quest in Felwood.", at = 1700000000 - 240 },
                { who = "Sunwalker", text = "Healer here, invite me too.", at = 1700000000 - 120 },
            }, [2] = { { who = "Aldric", text = "Loot council at nine.", at = 1700000000 - 200 } } } })()
    end, open = function(_, tab, GW)
        local Win = DaylightUI.Win
        local function settle()
            for _ = 1, 30 do
                stub.RunTimers()
                Win.Followers.Tick()
                local d = Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DaylightUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
        end
        local ns = DaylightUI.Guild
        ns.Data.Start()
        GW.ClubsLoad()
        GW.Motd("Raid Thursday at eight. Bring fire resist gear and flasks; we start Molten Core on time.")
        -- Last looked a while ago: Brannoc has leveled, Dorrik was promoted, Halvar
        -- joined and Taravast left since.
        local seen = {}
        for _, m in ipairs(GW.state.members) do
            if m.name ~= "Halvar" then seen[m.name] = { m.rank or 4, m.level } end
        end
        seen.Brannoc[2], seen.Dorrik[1], seen.Taravast = 50, 5, { 5, 40 }
        DaylightUI.DB.Character().guildSeen = { guild = "Lanterns of the Vale", at = 0, m = seen }
        _G.CommunitiesFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
        GW.Toggle()
        settle()
        local card = tab == "card"
        if card then tab = nil end
        if tab and tab ~= "" then stub.Key(function() ns.Window.ShowTab(tab, true) end) end
        settle()
        if card then
            for _, r in ipairs(ns.Data.Members()) do if r.name == "Brannoc" then ns.Roster.Pick(r) end end
            settle()
        end
        -- The fake game doesn't size a frame from its two anchors: give the pages
        -- their real size so the roster lays out across the whole page.
        local f = _G.DaylightUIGuild
        local hw, hh = ns.Window.W + (ns.Window.side.roster and ns.Window.SIDE or 0), ns.Window.H - Win.HEADER - 1
        f.host:SetSize(hw, hh)
        for _, p in pairs(f.pages) do p:SetSize(hw, hh) end
        if ns.Roster and ns.Roster.Render then ns.Roster.Render(true) end
        local mk = ns.Roster.page and ns.Roster.page.makeup
        if mk then
            mk:SetWidth(hw - 2 * Win.Parts.EDGE)
            mk:GetScript("OnSizeChanged")(mk)
        end
        if tab == "info" and ns.Info then ns.Info.Render(true) end
        if tab == "news" and ns.News then ns.News.Render(true) end
        settle()
        return f
    end },
    lfg = { about = "the group finder's List yourself [group: leading a party of 3] [find: Find a group] [listed: listed, Find narrowed to it] [filters: Find a group with the filter panel open] [whispers: the Whispers tab, one Location found, one not found, one searching]", world = "lfgworld", before = function(LW)
        LW.world({ languages = { "enUS", "deDE", "frFR", "esES" }, defaultLanguages = { enUS = true } })()
    end, open = function(_, how, LW)
        local Win = DaylightUI.Win
        local function settle()
            for _ = 1, 20 do
                stub.RunTimers()
                Win.Followers.Tick()
                local d = Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DaylightUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
        end
        LW.Toggle(1)
        settle()
        stub.Key(function() stub.lfg.Window.ShowTab((how == "find" or how == "filters") and "find" or how == "whispers" and "whispers" or "list", true) end)
        if how == "whispers" then
            local ns = stub.lfg
            local who = { ["Player-1"] = { "PRIEST", 14 }, ["Player-2"] = { "HUNTER", 15 }, ["Player-3"] = { "DRUID", 16 }, ["Player-4"] = { "MAGE", 22 } }
            _G.GetPlayerInfoByGUID = function(g) local p = who[g]; if p then return p[1], p[1], "", "", 2, "", "", p[2] end end
            ns.Order.Kind = function(name) return ({ ["Mira Dawnsong"] = "friend", ["Tuk Ironhide"] = "guild" })[name] end
            local id = 0
            local function say(text, name, guid)
                id = id + 1
                stub.FireEvent("CHAT_MSG_WHISPER", text, name, "", "", name, "", 0, 0, "", 0, id, guid)
            end
            say("is the healer spot still open?", "Sela Moonbrook", "Player-3")
            say("lf more dps? 22 mage here, have all spells", "Tovik Ashmantle", "Player-4")
            say("I can tank RFC, just finished my quests", "Tuk Ironhide", "Player-2")
            say("can heal WC if you still need one :)", "Mira Dawnsong", "Player-1")
            settle()
            stub.Key(function() ns.Lookup.Ask("Tuk Ironhide") end)
            settle()
            stub.Key(function() ns.Lookup.Ask("Sela Moonbrook") end)
            settle()
            LW.state.whoHold = true
            stub.Key(function() ns.Lookup.Ask("Tovik Ashmantle") end)
            settle()
        end
        if how == "filters" then
            settle()
            local ns = stub.lfg
            stub.Key(function() ns.Panel.Toggle() end)
            ns.Filters.state.need.HEALER = true
            ns.Filters.state.styles[4] = false
            ns.Filters.Changed()
        end
        if how == "listed" then
            local L = stub.lfg.Listing
            for _, b in ipairs(L.page.stack.used) do
                if b:IsShown() and b.spec and b.spec.kind == "act" then b:GetScript("OnClick")(b, "LeftButton"); break end
            end
            L.PickStyle(1)
            stub.Key(L.Post)
        end
        if how == "group" then
            LW.Group(3, true)
            stub.Key(function() _G.UnitSetRole("player", "HEALER") end)
        end
        settle()
        local fr = stub.lfg.Window.frame
        fr:ClearAllPoints()
        fr:SetPoint("CENTER", UIParent, "CENTER", 0, 0)   -- it follows the game's window, which has no place here
        return fr
    end },
    bags = { about = "the bag window, narrow [slot size] [plain: header off]", open = function(DUI, size)
        stub.RunTimers()
        _G.C_Container = setmetatable({
            GetContainerNumSlots = function(id) return id == 0 and 20 or 0 end,
            GetContainerNumFreeSlots = function(id) return id == 0 and 20 or 0, 0 end,
        }, { __index = function() return function() end end })
        DUI:Set("Bags", "iconSize", tonumber(size) or 26)
        DUI:Set("Bags", "columns", 7)
        if size == "plain" then DUI:Set("Bags", "showHeader", false) end
        stub.RunTimers()
        _G.DaylightUIBag:Show()
        stub.RunTimers()
        return _G.DaylightUIBag
    end },
    whispers = { about = "the whispers window (/dui whispers) with three conversations", open = function(DUI)
        stub.RunTimers()
        DUI:Set("Chat", "style", "daylight")
        stub.RunTimers()
        local CH = stub.chatModule
        for _, who in ipairs({ { "Lephoque", "got the key?" }, { "Aelith", "thanks for the run" }, { "Maren", "still on for tonight?" } }) do
            stub.FireEvent("CHAT_MSG_WHISPER", who[2], who[1], "", "", "", "", 0, 0, "", 0, 1, "Player-1-0001")
        end
        CH.Talk.Pin(CH.Talk.Get("w:Lephoque"), true)
        CH.Hub.Open()
        return CH.Hub.Frame()
    end },
    chat = { about = "the Daylight chat box, its panel showing [voice: the headset icon on]", open = function(DUI, opt)
        stub.RunTimers()
        DUI:Set("Chat", "style", "daylight")
        DUI:Set("Chat", "hides", "never")
        if opt == "voice" then DUI:Set("Chat", "voiceButton", true) end
        stub.RunTimers()
        return _G.DaylightUIChat
    end },
    chatfilter = { about = "the chat's Show window (what a tab shows) [tab number]", open = function(_, tab)
        stub.RunTimers()
        -- The game's default message colors (the fake game has none).
        local c = { SAY = { 1, 1, 1 }, WHISPER = { 1, 0.5, 1 }, PARTY = { 0.667, 0.667, 1 },
            RAID = { 1, 0.498, 0 }, GUILD = { 0.251, 1, 0.251 }, OFFICER = { 0.251, 0.753, 0.251 },
            CHANNEL = { 1, 0.753, 0.753 }, LOOT = { 0, 0.667, 0 }, COMBAT_XP_GAIN = { 0.435, 0.435, 1 },
            MONSTER_SAY = { 1, 1, 0.624 }, SYSTEM = { 1, 1, 0 }, YELL = { 1, 0.251, 0.251 },
            EMOTE = { 1, 0.502, 0.251 }, INSTANCE_CHAT = { 1, 0.498, 0.039 }, RAID_WARNING = { 1, 0.282, 0 },
            MONEY = { 1, 1, 0 }, COMBAT_FACTION_CHANGE = { 0.502, 0.502, 1 }, SKILL = { 0.333, 0.333, 1 },
            ACHIEVEMENT = { 1, 1, 0 }, RAID_BOSS_EMOTE = { 1, 0.867, 0 } }
        _G.ChatTypeInfo = _G.ChatTypeInfo or {}
        for t, v in pairs(c) do _G.ChatTypeInfo[t] = { r = v[1], g = v[2], b = v[3] } end
        _G.GetChannelList = function() return 1, "General", false, 2, "Trade", false, 5, "Heroes", false end
        stub.chatModule.Filter.Open(tonumber(tab) or 2)
        return _G.DaylightUIChatFilter
    end },
    craft = { about = "the profession window on an enchant [pick: no item picked yet]", world = "craftworld",
        before = function(PW)
            PW.world({ profs = { { name = "Enchanting", skillLine = 333, icon = 136244, spellID = 7411, rank = 142, max = 225, recipes = {
                { id = 201, name = "Enchant Bracer - Minor Stamina", cat = 10, difficulty = 1, enchant = true, mats = { { 4306, 3 } }, quality = 1 },
                { id = 202, name = "Enchant Bracer - Lesser Spirit", cat = 10, difficulty = 2, enchant = true, mats = { { 4306, 2 } }, quality = 1 },
                { id = 203, name = "Enchant Cloak - Minor Agility", cat = 11, difficulty = 3, enchant = true, mats = { { 2589, 1 } }, quality = 1 },
            } } } })()
        end, open = function(DUI, look, PW)
            PW.EnchantItems({ { guid = "Item-1", name = "Worn Leather Bracers", quality = 1 },
                { guid = "Item-2", name = "Silver-thread Cuffs", quality = 2 } })
            PW.SetBag(4306, 24)
            PW.SetBag(2589, 12)
            if look ~= "pick" then DUI.Craft.Make.SetTarget("Item-2") end
            PW.Open(333)
            for _ = 1, 20 do
                stub.RunTimers()
                DUI.Win.Followers.Tick()
                local d = DUI.Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
            local w = DUI.Craft.Window.frame
            w:ClearAllPoints()   -- it hangs from the parked game window, which has no place here
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            return w
        end },
    craftview = { about = "someone's linked profession, the small look-only window", world = "craftworld",
        before = function(PW) PW.world({ linked = true })() end,
        open = function(DUI, _, PW)
            PW.state.linkedName, PW.state.linkedSkill = "Barry Maannalaow", 81
            PW.Open(197)
            for _ = 1, 20 do
                stub.RunTimers()
                DUI.Win.Followers.Tick()
                local d = DUI.Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
            local w = DUI.Craft.View.frame
            w:ClearAllPoints()   -- it hangs from the parked game window, which has no place here
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            return w
        end },
    tooltip = { about = "the main tooltip on an item, Rich [simple: the skinned look] [secret: a line secret, the frame only] [player: a player's card] [pill: a mob in a fight] [compare: the item and what you have on] [spell: a spell's card] [math: the spell with Shift held] [cooldown: the spell cooling down on an action button] [loner: a player with no guild or target] [mob: a creature with a quest] [node: an herb you can pick] [mail: the minimap's mail icon, plain lines] [addons: the item with other addons' lines: prices, a score, quest rows, an unknown addon] [design player|mob|item|spell: the Tooltips page in Design mode]",
        before = function()
            _G.SNAP_TIP_POST = {}
            Enum.TooltipDataType = { Item = 0, Spell = 1, Unit = 2 }
            _G.TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function(kind, fn)
                SNAP_TIP_POST[kind] = SNAP_TIP_POST[kind] or {}
                table.insert(SNAP_TIP_POST[kind], fn)
            end }
            -- A tooltip's lines as the game keeps them (<name>TextLeft<i>).
            local function lined(tip)
                local name = tip:GetName()
                tip.__n = 0
                local function line(side, i)
                    local key = name .. "Text" .. side .. i
                    if not _G[key] then
                        local fs = tip:CreateFontString(key)
                        fs:SetFontObject(_G.GameTooltipText)
                        if i == 1 and side == "Left" then fs:SetPoint("TOPLEFT", tip, "TOPLEFT", 10, -10)
                        elseif side == "Left" then fs:SetPoint("TOPLEFT", _G[name .. "TextLeft" .. (i - 1)], "BOTTOMLEFT", 0, -2)
                        else fs:SetPoint("RIGHT", _G[name .. "TextLeft" .. i], "RIGHT", 40, 0) end
                        _G[key] = fs
                    end
                    return _G[key]
                end
                function tip:NumLines() return self.__n end
                function tip:ClearLines()
                    for i = 1, self.__n do line("Left", i):SetText(nil); line("Right", i):SetText(nil) end
                    self.__n = 0
                end
                function tip:AddDoubleLine(l, r, lr, lg, lb, rr, rg, rb)
                    self.__n = self.__n + 1
                    local left, right = line("Left", self.__n), line("Right", self.__n)
                    left:SetText(l); left:SetTextColor(lr or 1, lg or 1, lb or 1)
                    right:SetText(r); right:SetTextColor(rr or 1, rg or 1, rb or 1)
                end
                function tip:AddLine(t, r, g, b) self:AddDoubleLine(t, nil, r, g, b) end
                function tip:SetOwner(owner, anchor)
                    self.__owner, self.__anchor = owner, anchor
                    self:ClearLines()
                    local cleared = self:GetScript("OnTooltipCleared")
                    if cleared then cleared(self) end
                end
                function tip:GetOwner() return self.__owner end
                function tip:GetAnchorType() return self.__anchor end
                stub.TooltipSizes(tip)
                return tip
            end
            local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
            tip.NineSlice = CreateFrame("Frame", nil, tip)
            lined(tip)
            function tip:GetItem() return nil, "greaves" end
            tip:SetScript("OnShow", function(self) self:ClearPadding() end)
            tip:Hide()
            tip.shoppingTooltips = { lined(stub.CompareTooltip("ShoppingTooltip1")), lined(stub.CompareTooltip("ShoppingTooltip2")) }
            _G.ITEM_DELTA_DESCRIPTION = "If you replace this item, the following stat changes will occur:"
            _G.INVTYPE_LEGS, _G.EQUIPPED, _G.SHIFT_KEY_TEXT, _G.CTRL_KEY_TEXT = "Legs", "Equipped", "Shift", "Ctrl"
            stub.SetItems({
                greaves = { id = 19001, quality = 4, kind = "Armor", sub = "Plate", equip = "INVTYPE_LEGS",
                    icon = 134584, class = 4, subClass = 4, level = 66, dressable = true },
                legplates = { id = 19002, quality = 3, kind = "Armor", sub = "Plate", equip = "INVTYPE_LEGS",
                    icon = 134583, class = 4, subClass = 4, level = 58, dressable = true },
            })
        end,
        open = function(DUI, look)
            DUI:Set("Tooltip", "style", (look == "simple" or look == "verysimple") and look or "rich")
            stub.RunTimers()
            if look == "design" then
                -- The Tooltips page in Design mode, its sample on a card kind
                -- (player, mob, item or spell: the next word).
                local P = DUI.OptionsPanel
                P.Show("Tooltip.tooltip")
                P.SetDesign(true)
                stub.RunTimers()
                local kind = arg[3]
                local sample = P.Strip().Sample()
                if kind and sample then
                    sample.SetView(kind, true)
                    P.Refresh()
                    stub.RunTimers()
                end
                return _G.DaylightUIOptions
            end
            local tip = GameTooltip
            tip:SetOwner(UIParent, "ANCHOR_NONE")
            tip:ClearAllPoints()
            tip:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            if look == "mail" then
                -- As the minimap's mail icon writes it: plain lines, no data.
                tip:AddLine("Unread mail from:", 1, 0.82, 0)
                tip:AddLine("Thrall")
                tip:Show()
                tip:GetScript("OnUpdate")(tip, 0.02)
                return tip
            end
            local loner = look == "loner"
            if loner then look = "player" end
            if look == "player" or look == "pill" then
                stub.units.mouseover = look == "player" and { name = "Aelindra", lastName = "Moonvale", class = "MAGE",
                    isPlayer = true, level = 60, race = "Night Elf", guild = "Dawnwatch", guildRank = "Officer",
                    health = 100, maxHealth = 100, power = 72, maxPower = 100, powerToken = "MANA", friend = true }
                    or { name = "Gorvak", isPlayer = false, reaction = 2, health = 31, maxHealth = 100 }
                stub.units.mouseovertarget = look == "player" and { name = "Gorvak", isPlayer = false, reaction = 2 } or stub.units.player
                if loner then
                    stub.units.mouseover.guild, stub.units.mouseover.guildRank, stub.units.mouseovertarget = nil, nil, nil
                end
                function tip:GetUnit() return nil, "mouseover" end
                if look == "pill" then stub.EnterCombat(); stub.cursorPos = { 900, 600 } end
                DUI:Set("Tooltip", "buffs", true)
                stub.SetAuras("mouseover", "HELPFUL", { { icon = 135932 }, { icon = 135987 }, { icon = 136078 }, { icon = 135964 } })
                tip:AddLine(look == "player" and "Aelindra" or "Gorvak")
                tip:AddLine("Level 60")
                local data = { type = 2, lines = { {}, {} } }
                for _, fn in ipairs(SNAP_TIP_POST.ALL or {}) do fn(tip, data) end
                for _, fn in ipairs(SNAP_TIP_POST[2] or {}) do fn(tip, data) end
                tip:Show()
                tip:GetScript("OnUpdate")(tip, 0.02)
                return look == "pill" and _G.DaylightUITooltipPill or tip
            end
            if look == "mob" or look == "elite" or look == "rare" then
                -- The board's boar, with its quest (elite / rare: the same boar ranked up).
                stub.units.player.level = 22
                stub.units.mouseover = { name = "Ridgeback Boar", isPlayer = false, reaction = 2, level = 23,
                    health = 78, maxHealth = 100, creatureType = "Beast", classification = look ~= "mob" and look or nil }
                stub.units.mouseovertarget = stub.units.player
                function tip:GetUnit() return nil, "mouseover" end
                DUI.Npc.Data.QuestColor = function() return { 0.5, 0.88, 0.97 } end
                tip:AddLine("Ridgeback Boar")
                tip:AddLine("Level 23 Beast")
                tip:AddLine("Skinnable", 1, 0.82, 0)
                tip:AddLine("Boar Hides for Farmer Rowan")
                tip:AddLine(" - 6/10 Ridgeback hide")
                tip:AddLine(" - 8/8 Boars slain")
                local data = { type = 2, lines = { {}, {}, {}, { type = 17, id = 77 }, { type = 8 }, { type = 8 } } }
                for _, fn in ipairs(SNAP_TIP_POST.ALL or {}) do fn(tip, data) end
                for _, fn in ipairs(SNAP_TIP_POST[2] or {}) do fn(tip, data) end
                tip:Show()
                tip:GetScript("OnUpdate")(tip, 0.02)
                return tip
            end
            if look == "node" then
                stub.SetSkills({ { name = "Professions", isHeader = true }, { name = "Herbalism", rank = 125, maxRank = 150 } })
                tip:AddLine("Kingsblood")
                tip:AddLine("Herbalism", 0.25, 0.75, 0.25)
                local data = { type = 4, lines = { {}, {} } }
                for _, fn in ipairs(SNAP_TIP_POST.ALL or {}) do fn(tip, data) end
                tip:Show()
                tip:GetScript("OnUpdate")(tip, 0.02)
                return tip
            end
            if look == "spell" or look == "math" or look == "cooldown" then
                -- The board's spell, line for line as the game writes it.
                _G.MANA, _G.DAMAGE, _G.STRING_SCHOOL_FROST = "Mana", "Damage", "Frost"
                C_Spell.GetSpellTexture = function() return 135846 end
                C_Spell.GetSpellName = function() return "Rimecall" end
                C_Spell.GetSpellInfo = function(id) return { name = "Rimecall", castTime = 2500, spellID = id } end
                C_Spell.GetSpellPowerCost = function() return { { type = 0, name = "MANA", cost = 120 } } end
                _G.GetSpellBonusDamage = function() return 40 end
                if look == "cooldown" then
                    stub.ActionSlots({ [5] = { spellID = 116, cooldown = true, cdStart = GetTime() - 5.8, cdDuration = 10,
                        charges = true, chargesNow = 1, chargesMax = 2 } })
                    local button = CreateFrame("Button", nil, UIParent)
                    button.action = 5
                    tip:SetOwner(button, "ANCHOR_NONE")
                    tip:ClearAllPoints()
                    tip:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
                end
                tip:AddDoubleLine("Rimecall", "Rank 4", 1, 1, 1, 0.5, 0.5, 0.5)
                tip:AddDoubleLine("120 Mana", "30 yd range")
                tip:AddLine("2.5 sec cast")
                tip:AddLine("Hurls a shard of ice for 412 to 448 Frost damage and slows the target by 40% for 9 sec.", 1, 0.82, 0)
                local data = { type = 1, id = 116, lines = { {}, {}, {}, {} } }
                for _, fn in ipairs(SNAP_TIP_POST.ALL or {}) do fn(tip, data) end
                for _, fn in ipairs(SNAP_TIP_POST[1] or {}) do fn(tip, data) end
                tip:Show()
                if look == "math" then stub.shift = true end
                tip:GetScript("OnUpdate")(tip, 0.02)
                return tip
            end
            if look == "weapon" then
                tip:AddLine("Ironhide Cleaver", 0.64, 0.21, 0.93)
                tip:AddLine("Soulbound")
                tip:AddDoubleLine("Two-Hand", "Axe")
                tip:AddDoubleLine("46 - 86 Damage", "Speed 2.20")
                tip:AddLine("(30.0 damage per second)")
                tip:AddLine("+9 Strength")
                tip:AddLine("Equip: +22 Attack Power.", 0.1, 1, 0.1)
                tip:AddLine("Durability 85 / 85")
                local data = { type = 0, hyperlink = "greaves", lines = {} }
                for i = 1, tip:NumLines() do data.lines[i] = {} end
                for _, fn in ipairs(SNAP_TIP_POST.ALL or {}) do fn(tip, data) end
                for _, fn in ipairs(SNAP_TIP_POST[0] or {}) do fn(tip, data) end
                tip:Show()
                tip:GetScript("OnUpdate")(tip, 0.02)
                return tip
            end
            -- The board's item, line for line as the game writes it.
            tip:AddLine("Dawnforged Greaves", 0.64, 0.21, 0.93)
            tip:AddLine("Binds when equipped")
            tip:AddDoubleLine("Legs", "Plate")
            tip:AddLine("742 Armor")
            tip:AddLine("+24 Strength")
            tip:AddLine("+31 Stamina")
            tip:AddLine("Durability 98 / 100")
            tip:AddLine("Requires Level 58")
            tip:AddLine("Equip: Improves your chance to get a critical strike by 1%.", 0.1, 1, 0.1)
            tip:AddLine(" ")
            tip:AddLine("Dawnforged Battlegear (2/5)", 1, 0.82, 0)
            tip:AddLine("  Dawnforged Helm", 0.5, 0.5, 0.5)
            tip:AddLine("  Dawnforged Greaves")
            tip:AddLine(" ")
            tip:AddLine("Set: Increases attack power by 40.", 0.1, 1, 0.1)
            tip:AddLine("(4) Set: 5% chance on hit to heal you for 120.", 0.5, 0.5, 0.5)
            tip:AddLine("Sell Price: 3|A:coin-gold:0:0|a 42|A:coin-silver:0:0|a")
            if look == "secret" then GameTooltipTextLeft4:SetText(stub.Secret("742 Armor")) end
            local own = {}
            for i = 1, tip:NumLines() do own[i] = {} end
            local data = { type = 0, hyperlink = "greaves", lines = own }
            for _, fn in ipairs(SNAP_TIP_POST.ALL or {}) do fn(tip, data) end
            for _, fn in ipairs(SNAP_TIP_POST[0] or {}) do fn(tip, data) end
            if look == "addons" then
                -- Other addons' lines as they write them, after the game's.
                tip:AddLine(" ")
                tip:AddDoubleLine("Auction x3", "|cffffffff4|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 12|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t|r")
                tip:AddDoubleLine("|cff82c5ffDBMarket:|r", "3|cffffd70ag|r 87|cffc7c7cfs|r 50|cffeda55fc|r")
                tip:AddDoubleLine("Raider.IO M+ Score", "|cffff80002140|r")
                tip:AddLine(" ")
                tip:AddLine("[58] The Dawnforged Oath")
                tip:AddLine("   |cffffffffDawnforged Greaves: 0/1|r |cff999999[12%]|r")
                tip:AddLine(" ")
                tip:AddDoubleLine("|TInterface\\Icons\\INV_Misc_Bag_08:0|t Bags: 1", "Bank: 2")
                tip:AddLine("|cff999999Also on|r Aelindra, Moonvale")
            end
            tip:Show()
            tip:GetScript("OnUpdate")(tip, 0.02)
            if look ~= "compare" then return tip end
            -- What you have on, beside it, as the game's compare manager fills it.
            local shop = ShoppingTooltip1
            shop:SetOwner(tip, "ANCHOR_NONE")
            shop.CompareHeader:Show()
            shop.CompareHeader.Label:SetText("Equipped")
            shop:AddLine("Tarnished Legplates", 0, 0.44, 0.87)
            shop:AddDoubleLine("Legs", "Plate")
            shop:AddLine("646 Armor")
            shop:AddLine("+16 Strength")
            local shopData = { type = 0, hyperlink = "legplates", lines = { {}, {}, {}, {} } }
            for _, fn in ipairs(SNAP_TIP_POST.ALL or {}) do fn(shop, shopData) end
            for _, fn in ipairs(SNAP_TIP_POST[0] or {}) do fn(shop, shopData) end
            shop:AddLine(" ")
            shop:AddLine(ITEM_DELTA_DESCRIPTION, 1, 0.82, 0)
            for _, c in ipairs({ "+8 Strength", "+11 Stamina", "+1% Crit", "-96 Armor" }) do shop:AddLine(c) end
            shop:ClearAllPoints()
            shop:SetPoint("TOPLEFT", tip, "TOPRIGHT", 0, 0)
            shop:Show()
            -- One box around both, for the picture.
            local both = CreateFrame("Frame", nil, tip)
            both:SetPoint("TOPLEFT", tip, "TOPLEFT", 0, 0)
            both:SetPoint("BOTTOMRIGHT", tip, "BOTTOMRIGHT", shop:GetWidth(), 0)
            return both
        end },
    ah = { about = "the Auction House window [buy|gear|sell|sellcheck|auctions|bids]", world = "ahworld", before = function(AHW)
        AHW.Ruleset("PvE")
        local SWORD, HELM, CLOTH = 2207, 20001, 14047
        AHW.world({
            commodities = { [CLOTH] = true },
            favorites = { HELM },
            auctions = {
                { itemID = CLOTH, name = "Runecloth", count = 60, buyout = 60 * 10500, level = 50, classID = 7, subClassID = 5 },
                { itemID = CLOTH, name = "Runecloth", count = 200, buyout = 200 * 11800, level = 50, classID = 7, subClassID = 5 },
                { itemID = HELM, name = "Lionheart Helm", count = 1, buyout = 420000, quality = 4, level = 60, classID = 4, subClassID = 4, owner = "Brann" },
                { itemID = SWORD, name = "Short Sword", count = 1, buyout = 9000, quality = 2, level = 10, classID = 2, subClassID = 7, owner = "Brann" },
                { itemID = SWORD, name = "Short Sword", count = 1, buyout = 12000, minBid = 10500, bid = 10000, quality = 2, level = 10, classID = 2, subClassID = 7, owner = "Mira" },
                { itemID = SWORD, name = "Short Sword", count = 1, buyout = 0, minBid = 3000, quality = 2, level = 10, classID = 2, subClassID = 7, owner = "Kel" },
                { itemID = CLOTH, name = "Runecloth", count = 20, buyout = 20 * 12000, mine = true, classID = 7, subClassID = 5 },
                { itemID = 2025, name = "Bearded Axe", count = 1, buyout = 20000, bid = 3000, myBid = 3000, nextBid = 3300, classID = 2, timeLeft = 2 },
                { itemID = 2489, name = "Two-Handed Mace", count = 1, buyout = 0, minBid = 1000, bid = 6000, myBid = 5000, outbid = true, nextBid = 6300, classID = 2, timeLeft = 1 },
            },
            bags = { [0] = {
                { itemID = CLOTH, stackCount = 20, name = "Runecloth" },
                { itemID = SWORD, stackCount = 1, name = "Short Sword" },
            } },
        })()
        local world = CreateFrame("Frame")
        world:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
        world:SetScript("OnEvent", function(_, _, kind)
            if kind ~= AHW.AUCTIONEER then return end
            local f = rawget(_G, "AuctionHouseFrame")
            if not f then
                f = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
                f.CloseButton = CreateFrame("Button", nil, f)
                f:Hide()
                stub.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
            end
            f:Show()
        end)
    end, open = function(DUI, how, AHW)
        local Win = DUI.Win
        local function settle(n)
            for _ = 1, n or 30 do
                AHW.Frame()
                Win.Followers.Tick()
                local d = Win.Feel.Driver()
                if d then stub.RunOnUpdate(d, 1 / 30) end
                local m = DUI.Motion.Driver()
                if m then stub.RunOnUpdate(m, 1 / 30) end
            end
        end
        local A = stub.auctionhouse
        _G.GetMoney = function() return 1234567 end
        A.Store.MarkOffered(A.Ruleset.Key())
        AHW.Open()
        settle()
        -- the fake game doesn't size frames from their anchors: the tables' views
        local pages = A.Window.frame.pages
        pages.buy.table.view:SetSize(677, 380)
        pages.auctions.table.view:SetSize(880, 420)
        pages.sell.right.ah.view:SetSize(330, 200)
        how = how or "buy"
        if how == "sellcheck" then
            -- picked before its search answers: Post waits
            A.Window.ShowTab("sell")
            A.SellPage.Pick("14047", true)
            settle(3)
        elseif how == "sell" then
            A.Window.ShowTab("sell")
            AHW.Advance(20)
            settle()
            A.SellPage.Pick("2207", true)
        elseif how == "auctions" or how == "bids" then
            A.Window.ShowTab("auctions")
            AHW.Advance(30)
            settle()
            if how == "bids" then
                A.Window.frame.pages.auctions.chips.bids:Click()
                settle()
                for _, r in ipairs(A.AuctionsPage.Rows()) do if r.isBid and not r.high then A.AuctionsPage.Pick(r.auctionID) end end
            end
        else
            A.Window.ShowTab("buy")
            local page = A.Window.frame.pages.buy
            page.box:SetText(how == "gear" and "short sword" or "runecloth")
            page.box:GetScript("OnEnterPressed")(page.box)
            AHW.Settle()
            settle()
            if how == "gear" then
                A.BuyPage.PickItem(A.BuyPage.state.rows[1])
                AHW.Settle()
                settle()
                local steps = A.BuyPage.state.open and A.BuyPage.state.open.steps
                if steps then A.BuyPage.PickStep(steps[2]) end
            end
        end
        settle()
        return A.Window.frame
    end },
    procs = { about = "two proc flares up at once (Wings and Sunrise) in the Daylight accent [design,design]", open = function(DUI, arg)
        local one, two = string.match(arg or "", "^(%a+),(%a+)$")
        DUI:Set("general", "accent", "gradient")
        local P = stub.procs
        P.Alerts.Set("overpower", "design", one or "wings")
        P.Alerts.Set("victoryrush", "design", two or "sun")
        P.Flares.Show("overpower")
        P.Flares.Show("victoryrush")
        return P.Flares.holder
    end },
    npc = { about = "the NPC window's sample talk [immersive: the whole screen]", open = function(DUI, look)
        DUI:Set("NPC", "look", look == "immersive" and "immersive" or "window")
        DUI.Npc.Window.Sample()
        if look ~= "immersive" then return _G.DaylightUINpc end
    end },
}

local name, arg1 = arg[1], arg[2]
local recipe
if name == "--file" then
    recipe = dofile(arg[2])
    name, arg1 = arg[2]:match("([%w_%-]+)%.lua$") or "custom", arg[3]
else
    recipe = RECIPES[name or ""]
end
if not recipe then
    print("usage: py tools/snap.py <recipe> [arg]   or   py tools/snap.py --file my.lua [arg]")
    local names = {}
    for n in pairs(RECIPES) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do print(string.format("  %-9s %s", n, RECIPES[n].about)) end
    os.exit(1)
end

-- Text measured with the real fonts (tests/snaps/metrics.lua, made by snap.py), so
-- code that sizes or stacks things by their text lays out as in game. The tests
-- themselves keep the fake game's 7 px per letter.
local okMetrics, M = pcall(dofile, "tests/snaps/metrics.lua")
if okMetrics and type(M) == "table" then
    local function metricsOf(fs)
        local f = rawget(fs, "__font")
        local file = f and type(f[1]) == "string" and f[1]:lower():gsub("\\", "/"):match("([^/]+)$")
        return M.fonts[file or ""] or M.fonts[M.default], (f and tonumber(f[2])) or 12
    end
    -- A width from SetWidth, or from a left and a right anchor (as the client lays
    -- it out): the width a text wraps at.
    local SIDE = { LEFT = 0, RIGHT = 1 }
    local function side(point) return point:find("LEFT") and 0 or point:find("RIGHT") and 1 or 0.5 end
    local function widthOf(w, depth)
        depth = depth or 0
        if type(w) == "string" then w = _G[w] end
        if type(w) ~= "table" or depth > 12 then return nil end
        local own = tonumber(rawget(w, "__w"))
        if own and own > 0 then return own end
        local left, right
        for _, p in ipairs(rawget(w, "__points") or {}) do
            local rel = p[2] or rawget(w, "__parent")
            if p[1] == "ALL" then return widthOf(rel, depth + 1) end
            local s = side(p[1])
            if s == 0 then left = { rel, side(p[3] or p[1]), tonumber(stub.Plain(p[4])) or 0 } end
            if s == 1 then right = { rel, side(p[3] or p[1]), tonumber(stub.Plain(p[4])) or 0 } end
        end
        if not left or not right then
            if w == _G.UIParent then return rawget(w, "__w") end
            return nil
        end
        if left[1] == right[1] then
            local rw = widthOf(left[1], depth + 1)
            return rw and (rw * (right[2] - left[2]) + right[3] - left[3]) or nil
        end
        return nil
    end
    -- One letter at a time (for a multi-byte UTF-8 letter, the average width).
    local function lineWidth(m, size, line)
        local w = 0
        for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            w = w + (#ch == 1 and m.w[ch:byte()] or m.avg)
        end
        return w * size
    end
    stub.measure = function(fs, unbounded)
        local m, size = metricsOf(fs)
        local text = fs.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
            :gsub("|A.-|a", "  "):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|n", "\n")
        local limit = not unbounded and widthOf(fs) or nil
        if limit and limit <= 0 then limit = nil end
        local widest, lines = 0, 0
        for para in (text .. "\n"):gmatch("(.-)\n") do
            if limit and lineWidth(m, size, para) > limit then
                local cur = ""
                for word in para:gmatch("%S+") do
                    local test = cur == "" and word or (cur .. " " .. word)
                    if cur ~= "" and lineWidth(m, size, test) > limit then
                        widest, lines, cur = math.max(widest, lineWidth(m, size, cur)), lines + 1, word
                    else
                        cur = test
                    end
                end
                widest, lines = math.max(widest, lineWidth(m, size, cur)), lines + 1
            else
                widest, lines = math.max(widest, lineWidth(m, size, para)), lines + 1
            end
        end
        return widest, lines * (m.a + m.d) * size
    end
end

local world = recipe.world and require(recipe.world)
local opts = {}
for k, v in pairs(ALL) do opts[k] = v end
for _, k in ipairs(recipe.without or {}) do opts[k] = nil end
opts.character = recipe.character
opts.game = recipe.game
-- A character set up already (the setup guide stays shut), unless the recipe wants it.
opts.before = function()
    if recipe.before then recipe.before(world, arg1) end
    -- A player worth looking at: some health and rage gone.
    stub.units = stub.units or {}
    stub.units.player = stub.units.player or { name = "Tester", class = "WARRIOR", isPlayer = true, level = 20,
        health = 820, maxHealth = 1000, power = 35, maxPower = 100, reaction = 5 }
    if recipe.guide then return end
    _G.DaylightUIDB = _G.DaylightUIDB or {}
    local sv = _G.DaylightUIDB
    sv.installerSeen = 1e9
    sv.characters = sv.characters or {}
    local key = "Tester-" .. tostring(GetRealmName and GetRealmName() or "")   -- the fake game's player
    sv.characters[key] = sv.characters[key] or {}
    sv.characters[key].install = "installed"
end
local DUI = stub.Load(opts)
stub.FireEvent("PLAYER_ENTERING_WORLD")

-- Read straight from the fake game's tables, since in a fight the client's aura
-- buttons refuse every method call from addon code, as in game.
local function shown(w)
    while type(w) == "table" do
        if not rawget(w, "__shown") then return false end
        w = rawget(w, "__parent")
    end
    return true
end
local function scaleOf(w)
    local s = 1
    while type(w) == "table" do
        s = s * (tonumber(rawget(w, "__scale")) or 1)
        if rawget(w, "__ignoreScale") then break end
        w = rawget(w, "__parent")
    end
    return s
end
local function strataOf(w)
    while type(w) == "table" do
        local st = rawget(w, "__strata")
        if st then return st end
        w = rawget(w, "__parent")
    end
    return "MEDIUM"
end

-- Frames pass as in game: timers, the kit's moves, every shown OnUpdate.
local function step(dt)
    stub.RunTimers()
    stub.Advance(dt)
    if DUI.Win and DUI.Win.Followers then DUI.Win.Followers.Tick() end
    local f = EnumerateFrames()
    while f do
        local fn = rawget(f, "__scripts") and f.__scripts.OnUpdate
        if fn and shown(f) then pcall(fn, f, dt) end
        f = EnumerateFrames(f)
    end
end
local function settle(seconds)
    for _ = 1, math.floor(seconds * 30) do step(1 / 30) end
    stub.RunTimers()
end
settle(3)   -- the login fade-in
local GIF = os.getenv("SNAP_GIF")
local crop
if not GIF then
    crop = recipe.open(DUI, arg1, world)
    settle(recipe.settle or 2)   -- the window's glide and fade
end

-- What the client draws
local ids, nodes, queue, n
local function idOf(w)
    if type(w) == "string" then w = _G[w] end
    if type(w) ~= "table" or not rawget(w, "__type") then return nil end
    if not ids[w] then
        n = n + 1
        ids[w] = n
        queue[#queue + 1] = w
    end
    return ids[w]
end
local function plain(v)
    v = stub.Plain(v)
    if type(v) == "table" then return nil end   -- a value the fake game keeps as an object
    if type(v) == "number" and (v ~= v or v == math.huge or v == -math.huge) then return nil end
    return v
end
local function color(c)
    if type(c) ~= "table" then return nil end
    if c.r then return { plain(c.r), plain(c.g), plain(c.b), plain(c.a) or 1 } end
    return { plain(c[1]) or 1, plain(c[2]) or 1, plain(c[3]) or 1, plain(c[4]) or 1 }
end
local function effAlpha(w)
    local a = 1
    while type(w) == "table" do
        local v = plain(rawget(w, "__alpha"))   -- an animation group's is a flag (true), not an alpha
        a = a * (type(v) == "number" and v or 1)
        if rawget(w, "__ignoreParentAlpha") then break end
        w = rawget(w, "__parent")
    end
    return a
end

local function dump(w)
    local d = { id = ids[w], type = rawget(w, "__type"), name = rawget(w, "__name"), parent = idOf(rawget(w, "__parent")),
                visible = shown(w), alpha = effAlpha(w), scale = scaleOf(w),
                strata = strataOf(w), level = rawget(w, "__level") or 0,
                layer = rawget(w, "__layer"), sublevel = rawget(w, "__sublevel"),
                w = plain(rawget(w, "__w")), h = plain(rawget(w, "__h")), points = {} }
    for _, p in ipairs(rawget(w, "__points") or {}) do
        d.points[#d.points + 1] = { p[1], idOf(p[2]) or false, p[3] or p[1], plain(p[4]) or 0, plain(p[5]) or 0 }
    end
    local tex = rawget(w, "__texture")
    if type(tex) == "string" then d.texture = tex elseif type(tex) == "number" then d.textureId = tex end
    d.color = color(rawget(w, "__color"))
    d.vertex = color(rawget(w, "__vertex"))
    local g = rawget(w, "__gradient")
    if g then d.gradient = { g[1], color(g[2]), color(g[3]) } end
    d.texCoord = rawget(w, "__texCoord")
    d.blend = rawget(w, "__blend")
    d.desaturated = rawget(w, "__desaturated")
    d.atlas = rawget(w, "__atlas")
    d.wrap = rawget(w, "__wrap")
    d.horizTile, d.vertTile = rawget(w, "__horizTile") or nil, rawget(w, "__vertTile") or nil
    -- A leaned texture: how far its top and bottom corners are moved sideways.
    local vo = rawget(w, "__vertexOffsets")
    if vo then
        d.quad = {}
        for i = 1, 4 do d.quad[#d.quad + 1] = plain(vo[i] and vo[i][1]) or 0; d.quad[#d.quad + 1] = plain(vo[i] and vo[i][2]) or 0 end
    end
    if vo then d.lean = { plain(vo[1] and vo[1][1]) or 0, plain(vo[2] and vo[2][1]) or 0 } end
    if rawget(w, "__masks") then
        d.masks = {}
        for _, m in ipairs(w.__masks) do d.masks[#d.masks + 1] = idOf(m) end
    end
    if w.__type == "FontString" or w.__type == "EditBox" then
        local t = stub.Text(w)
        if type(t) ~= "string" then t = rawget(w, "__text") end
        if type(t) == "number" then t = tostring(t) end
        d.text = type(t) == "string" and t or nil
        local f = rawget(w, "__font")
        if f then d.font = { f[1], plain(f[2]), f[3] } end
        d.textColor = color(rawget(w, "__textColor"))
        d.justifyH, d.justifyV = rawget(w, "__justifyH"), rawget(w, "__justifyV")
        d.shadowOffset, d.shadowColor = rawget(w, "__shadowOffset"), color(rawget(w, "__shadowColor"))
        d.wrap = rawget(w, "__wordWrap")
    end
    if w.__type == "StatusBar" then
        d.bar = { min = plain(rawget(w, "__min")) or 0, max = plain(rawget(w, "__max")) or 1,
                  value = plain(rawget(w, "__value")) or 0, orientation = rawget(w, "__orientation"),
                  reverse = rawget(w, "__reverse"), fill = idOf(rawget(w, "__fill")),
                  color = color(rawget(w, "__barColor")) }
        local bt = rawget(w, "__barTexture")
        if type(bt) == "string" then d.bar.texture = bt end
    end
    if w.__type == "Line" then
        local function lineEnd(p) return p and { p[1], idOf(p[2]) or false, plain(p[3]) or 0, plain(p[4]) or 0 } or nil end
        d.from, d.to, d.thick = lineEnd(rawget(w, "__start")), lineEnd(rawget(w, "__end")), plain(rawget(w, "__thickness")) or 1
    end
    if w.__type == "ScrollFrame" then
        d.scrollChild = idOf(rawget(w, "__scrollChild"))
        d.vscroll, d.hscroll = plain(rawget(w, "__vScroll")) or 0, plain(rawget(w, "__hScroll")) or 0
    end
    d.clips = rawget(w, "__clips") or w.__type == "ScrollFrame" or nil
    return d
end

-- Every shown widget, then whatever they hang off (anchors, parents), however far.
local function collect()
    ids, nodes, queue, n = {}, {}, {}, 0
    idOf(_G.UIParent)
    local f = EnumerateFrames()
    while f do
        if shown(f) then idOf(f) end
        f = EnumerateFrames(f)
    end
    local i = 1
    while i <= #queue do
        nodes[#nodes + 1] = dump(queue[i])
        i = i + 1
    end
end

-- JSON, by hand (no library in the tests).
local function enc(v, out)
    local t = type(v)
    if t == "nil" then out[#out + 1] = "null"
    elseif t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "number" then out[#out + 1] = (v ~= v or v == math.huge or v == -math.huge) and "null" or string.format("%.6g", v)
    elseif t == "string" then
        out[#out + 1] = '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    elseif t == "table" then
        if #v > 0 or next(v) == nil then
            out[#out + 1] = "["
            for k = 1, #v do if k > 1 then out[#out + 1] = "," end; enc(v[k], out) end
            out[#out + 1] = "]"
        else
            out[#out + 1] = "{"
            local first = true
            for k, x in pairs(v) do
                if type(k) == "string" and type(x) ~= "function" then
                    if not first then out[#out + 1] = "," end
                    first = false
                    enc(k, out); out[#out + 1] = ":"; enc(x, out)
                end
            end
            out[#out + 1] = "}"
        end
    else out[#out + 1] = "null" end
end
local function write(path)
    collect()
    local out = {}
    enc({ screen = { stub.physW, stub.physH }, crop = crop and idOf(crop) or nil, nodes = nodes }, out)
    local fh = assert(io.open(path, "w"))
    fh:write(table.concat(out))
    fh:close()
end

if GIF then
    -- A moment before, the opening, then play (if any): one frame per step, 30 a second.
    local count = 0
    local function film(seconds, dt)
        for _ = 1, math.floor(seconds * 30) do
            if dt then step(dt) end
            count = count + 1
            write(string.format("%s/%04d.json", GIF, count))
            dt = 1 / 30
        end
    end
    film(0.2)
    crop = recipe.open(DUI, arg1, world)
    local secs = recipe.film or {}
    film(secs.open or 1.2, 0)
    if recipe.play then
        recipe.play(DUI, arg1, world)
        film(secs.play or 1.2, 0)
    end
    print(GIF .. ": " .. count .. " frames")
else
    local path = "tests/snaps/" .. name .. ".json"
    write(path)
    print(path .. ": " .. #nodes .. " pieces" .. (crop and "" or " (whole screen)"))
end
