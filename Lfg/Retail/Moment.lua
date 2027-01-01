-- What stands over a queue page's list on retail's group finder: the wait after leaving a
-- group early, a random dungeon's cooldown, "find more people?" when a group from the
-- finder lost someone, and a page with nothing for your level.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = DUI.Lfg.Retail
local Queue, Card = Retail.Queue, Retail.Card

local Moment = { NAMES = 8 }
Retail.Moment = Moment

local TOP = 50

-- refill: draws the page again after an answer. Returns the frame, kept as page.moment.
function Moment.New(page, refill)
    local m = CreateFrame("Frame", nil, page)
    m.title = Style.Text(m, Style.SIZE.title, "CENTER")
    m.title:SetPoint("BOTTOM", m, "CENTER", 0, 40)
    m.title:SetWidth(460)
    Style.InkText(m.title, "VALUE")
    m.sub = Style.Text(m, Style.SIZE.body, "CENTER")
    m.sub:SetPoint("TOP", m.title, "BOTTOM", 0, -10)
    m.sub:SetText(L["You can queue again in"])
    Style.InkText(m.sub, "LABEL")
    m.time = Style.Text(m, 28, "CENTER")
    m.time:SetPoint("TOP", m.sub, "BOTTOM", 0, -8)
    m.who = Style.Text(m, Style.SIZE.body, "CENTER")
    m.who:SetSpacing(5)
    -- More names than fit: the whole list on hover.
    m.names = CreateFrame("Frame", nil, m)
    m.names:SetAllPoints(m.who)
    m.names:SetScript("OnEnter", function(self)
        if not (self.lines and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        Tips.Clear()
        Tips.Title(DESERTER or L["Deserter"])
        for _, text in ipairs(self.lines) do Tips.Text(text) end
        Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    m.names:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    m.yes = W.Button(m, YES or L["Yes"], 30)
    m.yes:SetSize(130, 30)
    m.yes:SetPoint("TOPRIGHT", m.title, "BOTTOM", -4, -16)
    Parts.Tone(m.yes, "main")
    m.yes:SetScript("OnClick", function()
        page.offer = nil
        PartyLFGStartBackfill()
        refill()
    end)
    m.no = W.Button(m, L["Not now"], 30)
    m.no:SetSize(130, 30)
    m.no:SetPoint("TOPLEFT", m.title, "BOTTOM", 4, -16)
    m.no:SetScript("OnClick", function() page.offer = nil; refill() end)
    m.close = W.Button(m, CLOSE or L["Close"], 30)
    m.close:SetSize(130, 30)
    Parts.Tone(m.close, "main")
    m.close:SetScript("OnClick", function() if m.run then m.run() end; refill() end)
    m.art = m:CreateTexture(nil, "BACKGROUND")
    m.art:SetAllPoints(m)
    m:Hide()
    page.moment = m
    return m
end

local function party()
    local out = { deserter = false, wait = false }
    local raid = IsInRaid()
    for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
        local unit = (raid and "raid" or "party") .. i
        local p = { unit = unit, deserter = UnitHasLFGDeserter(unit), wait = UnitHasLFGRandomCooldown(unit) }
        out.deserter = out.deserter or p.deserter
        out.wait = out.wait or p.wait
        out[#out + 1] = p
    end
    return out
end

local function state(p, random)
    if p.deserter then return GetText("DESERTER", UnitSex(p.unit)) or L["Deserter"], Style.INK.BAD end
    if p.wait and random then return GetText("ON_COOLDOWN", UnitSex(p.unit)) or L["On cooldown@@player"], Style.INK.BAD end
    return GetText("READY", UnitSex(p.unit)) or READY or L["Ready@@player"], Style.INK.GOOD
end

local function named(p)
    local r, g, b = Style.ClassTextColor(select(2, UnitClass(p.unit)))
    return Parts.Hex({ r, g, b }) .. (DUI.UnitName(p.unit) or "") .. "|r"
end

-- What holds the queue back: { title, at, lines, cover } or nil. cover: over the whole
-- list, not only the pick. spec: random (a random dungeon is picked, so its cooldown
-- counts), free (the pick has no cooldown), other (another one in the list has none), or
-- raid (Raid Finder: only the deserters are named, and no cooldown counts).
function Moment.Held(spec)
    local group, random = party(), spec.random == true
    local mine, wait = Queue.Expires("GetLFGDeserterExpiration"), random and Queue.Expires("GetLFGRandomCooldownExpiration") or nil
    local h
    if mine or group.deserter then
        h = { at = mine, cover = true }
        if spec.raid then h.title = mine and RF_DESERTER_YOU or not mine and RF_DESERTER_OTHER
        -- Someone else left early, and you wait for a random of your own: your time counts.
        elseif not mine and wait and not spec.free then h.at, h.title = wait, LFG_RANDOM_COOLDOWN_YOU
        else h.title = mine and LFG_DESERTER_YOU or not mine and LFG_DESERTER_OTHER end
    elseif random and (wait or group.wait) then
        if spec.free then return nil end
        h = { title = wait and LFG_RANDOM_COOLDOWN_YOU or LFG_RANDOM_COOLDOWN_OTHER, at = wait, cover = not spec.other }
    end
    if not h then return nil end
    h.title = h.title or L["You can't queue yet."]
    if group.deserter or random and group.wait then
        h.lines, h.who = {}, {}
        for _, p in ipairs(group) do
            if p.deserter or random and p.wait then h.who[#h.who + 1] = named(p) end
            if not spec.raid then
                local text, ink = state(p, random)
                h.lines[#h.lines + 1] = named(p) .. "   " .. Parts.Hex(ink) .. text .. "|r"
            elseif p.deserter and not UnitIsUnit(p.unit, "player") then
                h.lines[#h.lines + 1] = named(p)
            end
        end
    end
    return h
end

local function timeLeft(at) return SecondsToTime(math.ceil(at - GetTime())) end

-- The same for under the button, where the list isn't covered: the sentence with its
-- time, and who else has to wait.
function Moment.Words(h)
    if not h then return nil end
    local text = h.title
    if h.at then text = text .. " " .. timeLeft(h.at) end
    if not h.cover and h.who and #h.who > 0 then text = text .. "\n" .. table.concat(h.who, ", ") end
    return text
end

-- h: Moment.Held's, or { title, cover, bare } for a page with nothing to queue for (bare:
-- over the card's room too), text (under the title), art (a picture behind it), close (a
-- Close button that runs this). Returns whether something stands over the list.
function Moment.Fill(page, h, category)
    local m = page.moment
    local offer = page.offer
    if h and h.bare then offer = nil end
    local on = offer ~= nil or (h ~= nil and h.cover)
    page.at = not offer and h and h.at or nil
    if on then
        m:ClearAllPoints()
        m:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP)
        m:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -(not offer and h.bare and 0 or Card.W) - Parts.EDGE, 12)
        m.title:SetText(offer and string.format(LFG_OFFER_CONTINUE or L["Find more people for %s?"], offer) or h.title)
        m.yes:SetShown(offer ~= nil)
        m.no:SetShown(offer ~= nil)
        if offer then m.yes.SetOff(LFD_IsEmpowered() == false or Queue.Mode(category) ~= nil) end
        local at = page.at
        local text = not offer and h.text or nil
        m.sub:SetWidth(460)
        m.sub:SetText(text or L["You can queue again in"])
        -- The game's own sentence can already end in "in:".
        m.sub:SetShown(text ~= nil or at ~= nil and not string.find(h.title, ":%s*$"))
        m.time:ClearAllPoints()
        m.time:SetPoint("TOP", m.sub:IsShown() and m.sub or m.title, "BOTTOM", 0, -8)
        m.run = not offer and h.close or nil
        m.close:SetShown(m.run ~= nil)
        m.art:SetShown(not offer and h.art ~= nil)
        if h and h.art then
            m.art:SetTexture(h.art)
            m.art:SetTexCoord(0.08, 0.92, 0.2, 0.8)
            m.art:SetAlpha(0.35)
        end
        m.time:SetShown(at ~= nil)
        if at then m.time:SetText(timeLeft(at)); Style.InkText(m.time, "pop") end
        local lines = not offer and h.lines or {}
        local more = #lines - Moment.NAMES
        local names = table.concat(lines, "\n", 1, math.min(#lines, Moment.NAMES))
        if more > 0 then names = names .. "\n" .. string.format(RF_COOLDOWN_ADDITIONAL_PEOPLE or L["And %d more"], more) end
        m.who:SetShown(#lines > 0)
        m.who:SetText(names)
        m.who:ClearAllPoints()
        m.who:SetPoint("TOP", at and m.time or text and m.sub or m.title, "BOTTOM", 0, -16)
        m.close:ClearAllPoints()
        m.close:SetPoint("TOP", #lines > 0 and m.who or m.sub, "BOTTOM", 0, -16)
        m.names.lines = more > 0 and lines or nil
        m.names:EnableMouse(more > 0)
    end
    W.EaseShown(m, on)
    page.table.view:SetShown(not on)
    return on
end

function Moment.Tick(page)
    if page.at then page.moment.time:SetText(timeLeft(page.at)) end
    if page.says and page.says.at then page.card.reason:SetText(Moment.Words(page.says)) end
end
-- The page's words for why the button is off; its clock ticks when they are these.
function Moment.Says(page, h, why)
    page.says = h and why == Moment.Words(h) and h or nil
    return why
end

-- Your group lost someone: asked once when the page opens, never over a list in use.
-- kinds: the subtypes of a group this page can fill up.
local function fits(kinds)
    if CanPartyLFGBackfill() ~= true then return false end
    local d = Queue.Info(GetPartyLFGID())
    return d ~= nil and d.sub ~= nil and kinds[d.sub] == true
end
function Moment.Offer(page, category, kinds)
    page.offer = nil
    local mode = Queue.Mode(category)
    if mode == "queued" or mode == "suspended" or not fits(kinds) then return end
    page.offer = (GetPartyLFGBackfillInfo())
end
-- The group filled up, or is another one now: nothing left to ask.
function Moment.Check(page, kinds) if page.offer and not fits(kinds) then page.offer = nil end end
