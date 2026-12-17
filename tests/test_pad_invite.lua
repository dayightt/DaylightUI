-- The game's invite box that asks for your role (Blizzard_LFGUtil
-- LFGInvitePopup), answered with a controller alone.
local stub = require("stub")
local Nav = require("fake_smartnav")

-- The game's box and its own click rules: a single role unless allowed more,
-- Accept only with a role picked.
local function gameBox()
    local f = CreateFrame("Frame", "LFGInvitePopup", UIParent)
    f:SetSize(306, 180); f:SetPoint("CENTER", UIParent, "CENTER", 0, 0); f:Hide()
    f.RoleButtons, f.log = {}, {}
    local accept = CreateFrame("Button", "LFGInvitePopupAcceptButton", f)
    accept:SetSize(115, 22); accept:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -3, 15)
    local decline = CreateFrame("Button", "LFGInvitePopupDeclineButton", f)
    decline:SetSize(115, 22); decline:SetPoint("LEFT", accept, "RIGHT", 6, 0)
    local function answer(what)
        return function()
            -- The client's rule for what an addon's own code can't do: only a
            -- real press answers, or the shared confirm boxes get tainted.
            T.truthy((stub.hardware or 0) > 0, what .. " comes from a key press")
            f.log[#f.log + 1] = what
            f:Hide()
        end
    end
    accept:SetScript("OnClick", answer("accept"))
    decline:SetScript("OnClick", answer("decline"))
    for i, role in ipairs({ "Tank", "Healer", "DPS" }) do
        local b = CreateFrame("Button", "LFGInvitePopupRoleButton" .. role, f)
        b:SetSize(70, 70); b:SetPoint("TOPLEFT", f, "TOPLEFT", 35 + (i - 1) * 85, -55)
        b:SetScript("OnClick", function()
            for _, o in ipairs(f.RoleButtons) do o.on = o == b end
            accept:Enable()
        end)
        f.RoleButtons[i] = b
    end
    -- roles: which can be picked; one alone comes picked, as the game does.
    function f.Invite(...)
        local n = select("#", ...)
        accept:Disable()
        for _, b in ipairs(f.RoleButtons) do b.on = false; b:Disable() end
        for i = 1, n do f.RoleButtons[(select(i, ...))]:Enable() end
        if n == 1 then f.RoleButtons[(...)].on = true; accept:Enable() end
        f:Show()
        stub.FireEvent("PARTY_INVITE_REQUEST", "Someone Else", true, true, true)
        Nav.Wait(0.3)
    end
    f.accept, f.decline = accept, decline
    return f
end

local function open(on)
    local box
    local DUI = stub.Load({ before = function() Nav.Install(on ~= false); box = gameBox() end })
    stub.RunTimers()
    if _G.DaylightUIInstaller and DaylightUIInstaller:IsShown() then DaylightUIInstaller:Hide() end
    Nav.Wait(1)
    return DUI, box
end

local function done() Nav.Remove(); _G.LFGInvitePopup = nil end

T.test("role invite: Select takes you to the box, the D-pad picks a role, X accepts", function()
    local DUI, box = open()
    box.Invite(1, 2, 3)
    T.isnil(Nav.Active(), "it waits: the D-pad stays with your character")
    Nav.Press("MENU_LEFT")
    Nav.Wait(0.3)
    T.eq(Nav.Active(), box)
    T.eq(Nav.Current(), box.RoleButtons[1], "starts on the first role")
    Nav.Press("X")
    T.eq(#box.log, 0, "no role yet: X does nothing")
    Nav.Press("RIGHT"); Nav.Wait(0.3)
    T.eq(Nav.Current(), box.RoleButtons[2])
    Nav.Press("A"); Nav.Wait(0.3)
    T.truthy(box.RoleButtons[2].on, "A picks the role")
    Nav.Press("X"); Nav.Wait(0.3)
    T.eq(table.concat(box.log, ","), "accept")
    T.isnil(Nav.Active(), "the D-pad is back with your character")
    T.eq(#Nav.manager.shown, 0)
    T.isnil(stub.overrides.PAD3, "X is the game's again")
    T.isnil(stub.overrides.PADBACK, "and Select")
    done()
end)

T.test("role invite: B declines, and the next invite works the same", function()
    local DUI, box = open()
    for _ = 1, 2 do
        box.log = {}
        box.Invite(1, 3)
        Nav.Press("MENU_LEFT"); Nav.Wait(0.3)
        T.eq(Nav.Active(), box)
        Nav.Press("B"); Nav.Wait(0.3)
        T.eq(table.concat(box.log, ","), "decline")
        T.eq(#Nav.manager.shown, 0)
    end
    done()
end)

T.test("role invite: with one role open it starts on Accept", function()
    local DUI, box = open()
    box.Invite(3)
    Nav.Press("MENU_LEFT"); Nav.Wait(0.3)
    T.eq(Nav.Current(), box.accept)
    Nav.Press("A"); Nav.Wait(0.3)
    T.eq(table.concat(box.log, ","), "accept")
    done()
end)

T.test("role invite: with a window open it joins the windows without taking the D-pad", function()
    local DUI, box = open()
    local f = DUI.Win.New({ name = "PadInviteWindow", title = "Test" })
    CreateFrame("Button", nil, f):SetSize(10, 10)
    f:Show(); Nav.Wait(0.5)
    T.eq(Nav.Active(), f)
    box.Invite(1, 2)
    T.eq(Nav.Active(), f, "the window keeps the D-pad")
    local listed
    for _, w in ipairs(Nav.manager.shown) do if w == box then listed = true end end
    T.truthy(listed, "LT and RT reach it")
    box:Hide(); Nav.Wait(0.3)   -- the invite ran out
    T.eq(Nav.Active(), f)
    T.eq(#Nav.manager.shown, 1)
    f:Hide(); Nav.Wait(0.5)
    done()
end)

T.test("role invite: one that comes in a fight waits for the fight to end", function()
    local DUI, box = open()
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    box.Invite(1, 2, 3)
    T.isnil(stub.overrides.PADBACK, "no key changes in a fight")
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    Nav.Wait(0.3)
    Nav.Press("MENU_LEFT"); Nav.Wait(0.3)
    T.eq(Nav.Active(), box)
    Nav.Press("B"); Nav.Wait(0.3)
    T.eq(table.concat(box.log, ","), "decline")
    done()
end)

T.test("role invite: a fight starting while you answer hands the buttons back", function()
    local DUI, box = open()
    box.Invite(1, 2, 3)
    Nav.Press("MENU_LEFT"); Nav.Wait(0.3)
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    T.eq(#Nav.manager.shown, 0)
    T.isnil(stub.overrides.PAD2, "B is an ability again")
    box:Hide(); Nav.Wait(0.3)
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    Nav.Wait(0.3)
    T.eq(#Nav.manager.shown, 0)
    T.isnil(stub.overrides.PADBACK)
    done()
end)

T.test("role invite: nothing changes with mouse and keyboard, and no script of ours sits on the box", function()
    local DUI, box = open(false)
    T.isnil(box:GetScript("OnShow"), "a hook here would taint the rest of the game's invite code")
    T.isnil(box:GetScript("OnHide"))
    box.Invite(1, 2, 3)
    T.isnil(stub.overrides.PADBACK)
    T.eq(#Nav.manager.shown, 0)
    box:Hide(); Nav.Wait(0.3)
    done()
end)
