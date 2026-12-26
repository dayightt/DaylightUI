-- Talking to a battlemaster with retail's group finder. The game opens its PvP window on
-- that battleground, or on Rated for an arena, but only once that window was loaded: the
-- first talk after a login joins the queue at once and shows nothing. Daylight UI's
-- window opens on the same page both times. Closing it ends the talk, and so does turning
-- to a page that isn't PvP; walking away closes it.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local Win = DUI.Win
local Retail = DUI.Lfg.Retail
local Data = Retail.Data

local Master = {}
Retail.Master = Master

local talking, left = false, false
local function open() return Retail.frame ~= nil and Win.IsOpen(Retail.frame) end
local function pvp(id) return id ~= nil and Data.On(id, "PVPUIFrame") end

local function endTalk()
    if not talking then return end
    talking = false
    if type(ClearBattlemaster) == "function" then DUI.SafeCall(ClearBattlemaster) end
end

-- The window turned to a page. The end of the talk is told by the game later on, and
-- must not close a page that has nothing to do with it.
function Master.Page(id)
    if talking and not pvp(id) then
        left = true
        endTalk()
    end
end
function Master.Shut()
    left = false
    endTalk()
end

DUI.RegisterEvent("BATTLEFIELDS_SHOW", function(_, arena)
    if not Retail.Ours() then return end
    talking, left = true, false
    local id = arena and "rated" or "quick"
    -- The game's own answer comes first: it may open the page itself.
    DUI.Soon(function() if talking and not (open() and Retail.page == id) then Retail.OpenAt(id) end end)()
end)

DUI.RegisterEvent("BATTLEFIELDS_CLOSED", function()
    local stay = left
    talking, left = false, false
    if not Retail.Ours() then return end
    if open() and pvp(Retail.page) then return Retail.Close() end
    -- The game shuts its window for this whatever this one shows, before or after now.
    if stay then
        Retail.Keep()
        DUI.Soon(Retail.Keep)()
    end
end)
