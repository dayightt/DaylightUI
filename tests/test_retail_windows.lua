-- On retail a new profile opens the game's own windows where Daylight UI's are
-- shaped for WoW: Forever (spellbook and talents, professions, character, guild,
-- inspect, social, quest log, auction house). The swap button on each still
-- brings Daylight UI's. Forever keeps Daylight UI's windows by default.
local stub = require("stub")

local WINDOWS = {
    { "Book", "enabled" }, { "Professions", "enabled" }, { "Character", "enabled" }, { "Guild", "enabled" },
    { "Inspect", "enabled" }, { "Social", "enabled" }, { "Quests", "journal" }, { "AuctionHouse", "enabled" },
}
-- These fit both games and stay Daylight UI's on retail too.
local KEPT = { { "NPC", "enabled" }, { "Mailbox", "enabled" } }

local function login(game)
    local DUI = stub.Load({ game = game, quests = true, auctionhouse = true })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    return DUI
end

T.test("retail: a new profile opens the game's spellbook, professions, character, guild, inspect, social, quest log and auction house", function()
    local DUI = login("retail")
    for _, w in ipairs(WINDOWS) do
        T.eq(DUI:Get(w[1], w[2]), false, w[1] .. "." .. w[2])
    end
    for _, w in ipairs(KEPT) do T.eq(DUI:Get(w[1], w[2]), true, w[1]) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail: picking Daylight UI's window is kept, and picking the game's again saves nothing", function()
    local DUI = login("retail")
    DUI:Set("Book", "enabled", true); stub.RunTimers()
    T.eq(DUI:Get("Book", "enabled"), true)
    DUI:Set("Book", "enabled", false); stub.RunTimers()
    T.eq(DUI:Get("Book", "enabled"), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever: Daylight UI's windows stay the default", function()
    local DUI = login("forever")
    for _, w in ipairs(WINDOWS) do T.eq(DUI:Get(w[1], w[2]), true, w[1] .. "." .. w[2]) end
    for _, w in ipairs(KEPT) do T.eq(DUI:Get(w[1], w[2]), true, w[1]) end
end)
