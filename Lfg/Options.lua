-- The group finder window's options, as data.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg

-- Rows of a part made for WoW: Forever alone, left off the options on retail.
local function foreverOnly(items)
    if DUI.IS_RETAIL then
        for _, item in ipairs(items) do item.hidden = function() return true end end
    end
    return items
end

local lookRows = foreverOnly(DUI.Options.LookRows("frameStyle", nil))

-- The words a message may hold, filled from you and the listing when it is sent.
local TOKENS = "%class%  %level%  %talents%  %role%  %dungeon%  %dungeon_en%"
local MSG_LABEL = 22      -- a box's label line
local MSG_GAP = 10        -- between the two boxes
local MSG_TOP = 6
local MSG_TOKENS = 34     -- the line of words under the boxes

-- One message box: its label, then the box, saved when it loses focus (Enter does
-- that too). get() gives the saved text, "" for the default, which shows as the hint.
local function messageBox(row, label, default, get, set)
    local W, Style = DUI.Widgets, DUI.Style
    local box = {}
    box.label = W.Font(row, W.BODY, Style.SIZE.body, Style.INK.TEXT)
    box.label:SetText(label)
    box.input = W.Input(row, { hint = default, maxLetters = ns.Say.MAX })
    box.input.hint.english = true   -- the default message: sent as it is, in English
    box.get = get
    local function save() set(box.input:GetText() or "") end
    box.input:HookScript("OnEditFocusLost", save)
    return box
end

local function placeBox(row, box, y)
    local W = DUI.Widgets
    box.label:ClearAllPoints()
    box.label:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, -y)
    box.input:ClearAllPoints()
    box.input:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, -(y + MSG_LABEL))
    box.input:SetPoint("TOPRIGHT", row, "TOPRIGHT", -W.PAD, -(y + MSG_LABEL))
    return y + MSG_LABEL + W.INPUT_H + MSG_GAP
end

-- Ask to Join's message is your character's own (it names your class and talents);
-- the invite message is the profile's setting.
local messages = {
    type = "custom", label = "Ask to Join and Invite messages",
    search = "whisper message ask to join invite",
    desc = "What Daylight UI whispers for you: to a group's leader when you click Ask to Join, and to a player after you invite them. Leave a box empty for the message shown in it.",
    build = function(row)
        local W, Style, L = DUI.Widgets, DUI.Style, DUI.L
        local Say = ns.Say
        row.ask = messageBox(row, L["Ask to Join message"], Say.ASK_DEFAULT,
            function()
                local text = Say.AskMessage()
                return text == Say.ASK_DEFAULT and "" or text
            end,
            function(text) Say.SetAskMessage(text) end)
        row.invite = messageBox(row, L["Invite message"], Say.INVITE_DEFAULT,
            function() return DUI:Get("GroupFinder", "inviteMessage") or "" end,
            function(text)
                text = string.match(text, "^%s*(.-)%s*$") or ""
                if text == Say.INVITE_DEFAULT then text = "" end
                if text ~= (DUI:Get("GroupFinder", "inviteMessage") or "") then DUI:Set("GroupFinder", "inviteMessage", text) end
            end)
        local y = placeBox(row, row.ask, MSG_TOP)
        y = placeBox(row, row.invite, y)
        row.tokens = W.Font(row, W.BODY, Style.SIZE.small, Style.INK.LABEL)
        row.tokens:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, -y)
        row.tokens:SetPoint("RIGHT", row, "RIGHT", -W.PAD, 0)
        row.tokens:SetJustifyH("LEFT")
        row.tokens:SetText(string.format(L["Words that fill in for you: %s"], TOKENS))
        row.height = y + MSG_TOKENS
    end,
    update = function(row)
        for _, box in ipairs({ row.ask, row.invite }) do
            if not box.input:HasFocus() then box.input:SetText(box.get()) end
        end
    end,
    height = function(row) return row.height or (MSG_TOP + 2 * (MSG_LABEL + DUI.Widgets.INPUT_H + MSG_GAP) + MSG_TOKENS) end,
}

ns.OPTIONS = { pages = {
    { id = "window", label = "Group Finder",
      desc = "Finding a group, listing yourself and the who list, in one window, in Daylight UI style.",
      groups = {
        { label = "Window", items = foreverOnly({
            { type = "toggle", key = "enabled", label = "Daylight UI style group finder window",
              desc = "Opening the group finder shows Daylight UI's window: groups to join, listing yourself, and who's about. Turn it off to use the game's own window, in Daylight UI's look. Each window also has a button to switch to the other." },
            { type = "slider", key = "scale", label = "Group finder scale", min = 0.7, max = 1.3, step = 0.05, unit = "x",
              desc = "How big the window is." },
            { type = "dropdown", key = "activitySort", label = "Sort activities by", since = "1.6.4",
              values = { level = "Level", name = "Name" }, order = { "level", "name" },
              desc = "How dungeons, quests and zones are listed when you list yourself: lowest level first, or A to Z. The Sort button on that page changes it too." },
        }) },
        { label = "Find a group", items = foreverOnly({
            { type = "toggle", key = "showNotes", label = "Show notes in the list",
              desc = "Each group's note shows on its own line under the group. When off, the note shows only when you hover the group or open it." },
            { type = "toggle", key = "marks", label = "Mark friends and guild members",
              desc = "A small icon before the name of a friend or guild member; hover it to see which. They come first in the list either way." },
            { type = "dropdown", key = "soloSort", label = "Sort solo players by",
              choices = function()
                  local values = {}
                  for _, k in ipairs(ns.Order.SOLO_SORTS) do values[k] = ns.Order.SortWord(k) end
                  return values, ns.Order.SOLO_SORTS
              end,
              desc = "The order of players listed alone, after your friends and guild members." },
        }) },
        { label = "Whispers", items = foreverOnly({
            { type = "slider", key = "whisperLog", label = "Whispers kept", min = 50, max = 500, step = 50,
              search = "whisper whispers tab log history messages kept",
              desc = "How many whispers the Whispers tab lists, newest first. When it is full, the oldest one goes. The list starts empty after a reload or logout." },
            messages,
        }) },
        { label = "Borders and background", items = lookRows },
    } },
} }
