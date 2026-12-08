local stub = require("stub")   -- T (test helpers) is a global set by tests/run.lua

-- The seams that let another addon (DaylightMogul) copy this fake game.
T.test("reset clears every name in RESET_GLOBALS", function()
    stub.RESET_GLOBALS[#stub.RESET_GLOBALS + 1] = "MogulProbeGlobal"
    _G.MogulProbeGlobal = 1
    stub.Reset()
    T.isnil(rawget(_G, "MogulProbeGlobal"))
    table.remove(stub.RESET_GLOBALS)
end)
T.test("reset still clears our own globals by default", function()
    _G.DaylightUIDB, _G.DaylightUI, _G.SLASH_DAYLIGHTUI1 = {}, {}, "/dui"
    stub.Reset()
    T.isnil(rawget(_G, "DaylightUIDB"))
    T.isnil(rawget(_G, "DaylightUI"))
    T.isnil(rawget(_G, "SLASH_DAYLIGHTUI1"))
end)
T.test("LoadFiles is exported", function() T.eq(type(stub.LoadFiles), "function") end)
T.test("FinishFade settles the feelOwner's windows", function()
    stub.Reset()
    local settled
    stub.feelOwner = { Win = { Feel = { Settle = function(f) settled = f end } } }
    local f = CreateFrame("Frame")
    stub.FinishFade(f)
    stub.feelOwner = nil
    T.eq(settled, f)
end)

-- A frame that registers while the event is being handed out misses it (seen in game);
-- MidDispatch("hears") is the old way, for code that must work either way.
for _, mode in ipairs({ "deaf", "hears" }) do
    T.test("a frame registered during an event's dispatch: " .. mode, function()
        stub.Reset()
        if mode == "hears" then stub.MidDispatch(mode) end
        local heard = 0
        local a = CreateFrame("Frame")
        local b = CreateFrame("Frame")
        b:SetScript("OnEvent", function() heard = heard + 1 end)
        -- B gave the event up and takes it back, as Lookup gives it back to the game's list.
        b:RegisterEvent("WHO_LIST_UPDATE")
        b:UnregisterEvent("WHO_LIST_UPDATE")
        a:RegisterEvent("WHO_LIST_UPDATE")
        a:SetScript("OnEvent", function() b:RegisterEvent("WHO_LIST_UPDATE") end)
        stub.FireEvent("WHO_LIST_UPDATE")
        T.eq(heard, mode == "deaf" and 0 or 1, "the first time")
        stub.FireEvent("WHO_LIST_UPDATE")
        T.eq(heard, mode == "deaf" and 1 or 2, "the next one")
        T.eq(b:IsEventRegistered("WHO_LIST_UPDATE"), true)
    end)
end
