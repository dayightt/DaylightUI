-- Tracked recipes. Tracking is the game's own (C_TradeSkillUI.SetRecipeTracked, the
-- same list its profession window's Track checkbox keeps), and the game shows it in
-- its objective tracker. Daylight UI's quest tracker takes that tracker's place, so
-- while it does, this small panel shows each tracked recipe and what it still needs,
-- have / need from the bags. A click on a recipe's name opens it; a right-click
-- stops tracking it.

local _, DUI = ...
DUI.Craft = DUI.Craft or {}
local ns = DUI.Craft
local L = DUI.L
local Style = DUI.Style

local Track = {}
ns.Track = Track

Track.W = 230
Track.PAD = 10
Track.HEAD = 20        -- a recipe's name row
Track.LINE = 16        -- one material
Track.GAP = 6          -- between recipes
Track.MOVER = "craft.track"
Track.DEFAULT = { "LEFT", nil, "LEFT", 40, 160 }
Track.EVENTS = { "TRACKED_RECIPE_UPDATE", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "SKILL_LINES_CHANGED" }

local function TS() return type(C_TradeSkillUI) == "table" and C_TradeSkillUI or nil end

local function call(name, ...)
    local ts = TS()
    local fn = ts and ts[name]
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    return ok and a or nil
end

-- The game's tracker is gone while the quest tracker has taken over: only then is
-- this panel needed. On retail the quest tracker lists recipes itself.
function Track.Needed() return DUI.questsOwnTracker == true and not DUI.IS_RETAIL end

-- Tracked recipe ids (recrafts aren't a thing on Forever).
function Track.IDs()
    local out = {}
    local ids = call("GetRecipesTracked", false)
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        if type(id) == "number" and not DUI.IsSecret(id) then out[#out + 1] = id end
    end
    return out
end

function Track.Is(id) return call("IsRecipeTracked", id, false) == true end

function Track.Set(id, on)
    call("SetRecipeTracked", id, on and true or false, false)
    Track.Soon()
end

-- Name and materials of a tracked recipe, read whether or not its profession is open.
-- A schematic never changes, so the profession window's cached one is used.
function Track.Read(id)
    local s = ns.Data.Schematic(id) or call("GetRecipeSchematic", id, false)
    local name = type(s) == "table" and type(s.name) == "string" and s.name or nil
    if not name then
        local info = call("GetRecipeInfo", id)
        name = type(info) == "table" and type(info.name) == "string" and info.name or ""
    end
    return { id = id, name = name, mats = ns.Data.Materials(id) }
end

-- Building

local holder

local function headTip(b)
    local Tips = DUI.Tips
    if not (GameTooltip and Tips) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    Tips.Title(b.recipe and b.recipe.name or "")
    Tips.Hint(L["Click: open the recipe"])
    Tips.Hint(L["Shift-click: link it, or stop tracking"])
    Tips.Hint(L["Right-click: more"])
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local matTip = DUI.Win.Parts.ItemTip(function(b)
    if not (GameTooltip and b.itemID) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if type(GameTooltip.SetItemByID) == "function" then GameTooltip:SetItemByID(b.itemID) end
    GameTooltip:Show()
end)

local function hideTip(b)
    if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
end

-- A click, the game's tracker's way (OnBlockHeaderClick): Shift links the recipe
-- while a chat box is open, Shift without one stops tracking it, else it opens.
function Track.Click(r)
    local mod = type(IsModifiedClick) == "function" and IsModifiedClick
    local U = type(ChatFrameUtil) == "table" and ChatFrameUtil or nil
    if mod and mod("CHATLINK") and U and type(U.GetActiveWindow) == "function" and U.GetActiveWindow() then
        local link = call("GetRecipeLink", r.id)
        if type(link) == "string" then DUI.InsertLink(link) end
        return
    end
    if mod and mod("RECIPEWATCHTOGGLE") then return Track.Set(r.id, false) end
    call("OpenRecipe", r.id)
end

-- Right-click: View Recipe (while the spell is known) and Untrack.
function Track.Menu(owner, r)
    local keys, values = {}, {}
    local SB = C_SpellBook
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    if SB and type(SB.IsSpellInSpellBook) == "function" and SB.IsSpellInSpellBook(r.id, bank, false) == true then
        keys[1], values.view = "view", PROFESSIONS_TRACKING_VIEW_RECIPE or L["View Recipe"]
    end
    keys[#keys + 1], values.untrack = "untrack", PROFESSIONS_UNTRACK_RECIPE or L["Untrack"]
    DUI.Widgets.OpenMenu(owner, keys, values, nil, function(k)
        if k == "view" then call("OpenRecipe", r.id) else Track.Set(r.id, false) end
    end, nil, { atCursor = true })
end

local function makeHead()
    local b = CreateFrame("Button", nil, holder)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.text:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        Style.InkText(self.text, "pop")
        headTip(self)
    end)
    b:SetScript("OnLeave", function(self)
        Style.InkText(self.text, "VALUE")
        hideTip(self)
    end)
    b:SetScript("OnClick", function(self, button)
        local r = self.recipe
        if not r then return end
        if DUI.Sound then DUI.Sound.Play("click") end
        if button == "RightButton" then return Track.Menu(self, r) end
        Track.Click(r)
    end)
    return b
end

local function makeMat()
    local b = CreateFrame("Frame", nil, holder)
    b:EnableMouse(true)
    b.count = Style.Text(b, Style.SIZE.small, "LEFT")
    b.count:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.name = Style.Text(b, Style.SIZE.small, "LEFT")
    b.name:SetPoint("LEFT", b.count, "RIGHT", 6, 0)
    b.name:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", matTip)
    b:SetScript("OnLeave", hideTip)
    return b
end

local function build()
    if holder then return holder end
    holder = CreateFrame("Frame", "DaylightUICraftTrack", UIParent)
    holder:SetSize(Track.W, 40)
    holder:SetFrameStrata("LOW")
    holder:Hide()
    Style.Shell(holder)
    holder.heads, holder.mats = {}, {}
    Track.holder = holder
    DUI.Movers.Register(holder, Track.MOVER, "Tracked recipes", Track.DEFAULT)
    Track.SetupPad()
    return holder
end

-- Controller, in the game's controller mode: one of the pieces the game's Select
-- steps through (Pad.HudAdd) while it shows. A opens the recipe the D-pad is
-- on, Y gives its menu (View Recipe, Untrack), as a right-click does. It
-- counts as shown until it starts leaving (no recipes left): its alpha is
-- only below 1 while it eases in or out, and no fade mode of its own fades it.
-- Set up in every profile; it all rests until the game's controller mode is on.
function Track.SetupPad()
    local Pad = DUI.Pad
    if Track.padSet or not (Pad and Pad.HudAdd) then return end
    Track.padSet = true
    holder.padFirst = function()
        for _, b in ipairs(holder.heads) do if b:IsShown() and b.recipe then return b end end
    end
    holder.padKeys = {
        -- Not the game's CONTEXT_ACTION_LABEL_MORE_ACTIONS: in Russian it says "Of details".
        { key = "Y", label = L["More"],
          when = function(b) return b ~= nil and b.recipe ~= nil end,
          run = function(b) if b and b.recipe then Track.Menu(b, b.recipe) end end },
    }
    Pad.Follow(holder, function() Pad.Leaving(holder) end, true)
    Pad.HudAdd(holder, function() return holder:IsVisible() and not holder.leaving end, Pad.HUD_ORDER.recipes)
    holder:HookScript("OnShow", function() C_Timer.After(0, Pad.HudChanged) end)
    holder:HookScript("OnHide", function() Pad.Leaving(holder); C_Timer.After(0, Pad.HudChanged) end)
end

-- Filling

local function take(pool, make, i)
    local b = pool[i]
    if not b then b = make(); pool[i] = b end
    b:Show()
    return b
end

-- Draws the list. Each count eases in when it changes (a bag filling up), and the
-- whole panel fades in as the first recipe is tracked and out after the last.
-- Track.counts holds what each recipe's material showed last time, keyed by
-- countKey; Track.next is filled on each draw and the two swap.
Track.counts, Track.next = {}, {}

-- Item ids stay far under this, so one number keys a recipe and a material.
local KEY_SPAN = 1e7
local function countKey(id, itemID) return id * KEY_SPAN + itemID end

function Track.Fill()
    local ids = Track.IDs()
    local want = Track.Needed() and #ids > 0
    Track.missing = nil
    if not want then
        if holder and holder:IsShown() and not holder.leaving then
            holder.leaving = true
            local M = DUI.Motion
            M.Tween(holder, holder:GetAlpha(), 0, M.NORMAL, function(a) holder:SetAlpha(a) end, function()
                if holder.leaving then holder:Hide(); holder.leaving = nil end
            end)
        end
        return
    end
    build()
    local INK = Style.INK
    local y, nh, nm = Track.PAD, 0, 0
    local w = Track.W - 2 * Track.PAD
    local seen = wipe(Track.next)
    for i, id in ipairs(ids) do
        local r = Track.Read(id)
        if r.name == "" then Track.missing = true end
        if i > 1 then y = y + Track.GAP end
        nh = nh + 1
        local head = take(holder.heads, makeHead, nh)
        head.recipe = r
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", holder, "TOPLEFT", Track.PAD, -y)
        head:SetSize(w, Track.HEAD)
        head.text:SetText(r.name)
        Style.InkText(head.text, head:IsMouseOver() and "pop" or "VALUE")
        y = y + Track.HEAD
        for _, m in ipairs(r.mats) do
            nm = nm + 1
            local b = take(holder.mats, makeMat, nm)
            b.itemID = m.itemID
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", holder, "TOPLEFT", Track.PAD + 8, -y)
            b:SetSize(w - 8, Track.LINE)
            -- The count's text is only made again when it changed.
            if b.have ~= m.have or b.need ~= m.need then
                b.have, b.need = m.have, m.need
                b.count:SetText(string.format(L["%d / %d"], m.have, m.need))
            end
            Style.InkText(b.count, m.have >= m.need and "GOOD" or "pop")
            if not m.name then Track.missing = true end
            b.name:SetText(m.name or (RETRIEVING_ITEM_INFO or L["Loading..."]))
            Style.InkText(b.name, m.have >= m.need and "LABEL" or "TEXT")
            local key = countKey(id, m.itemID)
            seen[key] = m.have
            local was = Track.counts[key]
            if was and was ~= m.have and DUI.Motion then
                DUI.Motion.Fade(b.count, 0.3, 1, DUI.Motion.FAST)
            end
            y = y + Track.LINE
        end
    end
    Track.next, Track.counts = Track.counts, seen
    for i = nh + 1, #holder.heads do holder.heads[i]:Hide() end
    for i = nm + 1, #holder.mats do holder.mats[i]:Hide() end
    holder:SetHeight(y + Track.PAD)
    if not holder:IsShown() or holder.leaving then
        local from = holder.leaving and holder:GetAlpha() or 0
        holder.leaving = nil
        holder:SetAlpha(from)
        holder:Show()
        local M = DUI.Motion
        M.Tween(holder, from, 1, M.NORMAL, function(a) holder:SetAlpha(a) end)
    end
end

-- Events come in bursts (a craft touches the bags many times): one read the next
-- frame covers them.
Track.Soon = DUI.Soon(function() Track.Fill() end)

-- Item info for any item anywhere fires GET_ITEM_INFO_RECEIVED, so it only matters
-- while a tracked name is still loading.
function Track.OnEvent(event)
    if event == "GET_ITEM_INFO_RECEIVED" and not Track.missing then return end
    Track.Soon()
end

-- Started at login whatever the profession window: tracking is the game's, and a
-- tracked recipe needs showing out in the world too.
function Track.Init()
    if Track.started then return end
    Track.started = true
    for _, e in ipairs(Track.EVENTS) do DUI.RegisterEvent(e, Track.OnEvent) end
    Track.Fill()
end
