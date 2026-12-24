local stub = require("stub")   -- T (test helpers) is a global set by tests/run.lua

-- Patch notes: the data, the "seen" state, the page and the rail's NEW tag.

T.test("the notes are well formed", function()
    local DUI = stub.Load()
    local errs = DUI.Notes.Validate(DUI.PatchNotes)
    T.eq(#errs, 0, table.concat(errs, "; "))
end)

T.test("bad notes are reported", function()
    local DUI = stub.Load()
    local errs = DUI.Notes.Validate({
        { version = "1.0", date = "30/09", fixed = { { "Area" } } },
        { version = "Unreleased" },
        { version = "1.0" },
    })
    T.eq(#errs, 4, table.concat(errs, "; "))
end)

T.test("the newest release matches the .toc version", function()
    local DUI = stub.Load()
    local f = assert(io.open("DaylightUI.toc", "r"))
    local toc = f:read("*a")
    f:close()
    T.eq(DUI.Notes.Latest(), string.match(toc, "## Version:%s*(%S+)"))
end)

T.test("Latest skips Unreleased", function()
    local DUI = stub.Load()
    DUI.PatchNotes = { { version = "Unreleased" }, { version = "2.0" }, { version = "1.0" } }
    T.eq(DUI.Notes.Latest(), "2.0")
    DUI.PatchNotes = { { version = "Unreleased" } }
    T.isnil(DUI.Notes.Latest())
    T.falsy(DUI.Notes.IsNew())
end)

T.test("a first install counts as fresh; an earlier session's table does not", function()
    local DUI = stub.Load()
    T.eq(DUI.DB.fresh, true)
    local saved = _G.DaylightUIDB
    DUI = stub.Load({ before = function() _G.DaylightUIDB = saved end })
    T.eq(DUI.DB.fresh, false)
end)

T.test("a first install has read the notes already", function()
    local DUI = stub.Load()
    DUI.Notes.OnLogin()
    T.eq(DUI.DB.Root().notesSeen, DUI.Notes.Latest())
    T.falsy(DUI.Notes.IsNew())
end)

T.test("an existing install sees new notes until they are marked seen", function()
    local DUI = stub.Load()
    DUI.DB.fresh = false
    DUI.DB.Root().notesSeen = nil   -- Load() already ran the login as a fresh install
    DUI.Notes.OnLogin()
    T.isnil(DUI.DB.Root().notesSeen)
    T.truthy(DUI.Notes.IsNew())
    DUI.Notes.MarkSeen()
    T.falsy(DUI.Notes.IsNew())
    DUI.DB.Root().notesSeen = "0.0.1"
    T.truthy(DUI.Notes.IsNew(), "an older version seen")
end)

local SAMPLE = {
    { version = "Unreleased" },
    { version = "2.0", date = "2026-10-01", summary = "Big one.",
      new = { { "Buffs", "A thing" } }, fixed = { { "Chat", "Another thing" }, { "Bags", "A third" } } },
    { version = "1.0", date = "2026-09-01", fixed = { { "Core", "Old fix" } } },
}

T.test("Unreleased is left out until it has lines", function()
    local DUI = stub.Load()
    DUI.PatchNotes = SAMPLE
    T.eq(#DUI.Notes.Shown(), 2)
    SAMPLE[1].new = { { "Core", "Soon" } }
    T.eq(#DUI.Notes.Shown(), 3)
    SAMPLE[1].new = nil
end)

T.test("the page draws one card per version in the Appearance font", function()
    local DUI = stub.Load()
    DUI.PatchNotes = SAMPLE
    DUI.Style.FONT = "Fonts\\picked.ttf"
    local originalSetFace, faceCalls = DUI.Style.SetFace, {}
    DUI.Style.SetFace = function(fs, ...)
        faceCalls[fs] = (faceCalls[fs] or 0) + 1
        return originalSetFace(fs, ...)
    end
    local ok, err = pcall(function()
        DUI.OptionsPanel.Show("patchnotes")
        local row = DUI.Notes.row
        T.truthy((faceCalls[row.cards[1].title] or 0) >= 2, "patch note refreshes use Style.SetFace")
        T.eq(row.cards[1].title:GetText(), "DaylightUI 2.0")
        T.eq(row.cards[1].date:GetText(), "2026-10-01")
        T.eq((row.cards[1].title:GetFont()), "Fonts\\picked.ttf")
        T.eq((row.cards[1].lines[1].text:GetFont()), "Fonts\\picked.ttf")
        T.eq((row.cards[1].lines[1].area:GetFont()), "Fonts\\picked.ttf")
        T.eq(row.cards[1].lines[1].area:GetText(), "Buffs")
        T.eq(row.cards[1].lines[1].text:GetText(), "A thing")
        T.eq(row.cards[2].title:GetText(), "DaylightUI 1.0")
    end)
    DUI.Style.SetFace = originalSetFace
    if not ok then error(err, 0) end
end)

T.test("the newest release is open, older ones fold and unfold", function()
    local DUI = stub.Load()
    DUI.PatchNotes = SAMPLE
    DUI.OptionsPanel.Show("patchnotes")
    local row = DUI.Notes.row
    T.truthy(DUI.Notes.IsOpen("2.0"))
    T.falsy(DUI.Notes.IsOpen("1.0"))
    local folded = row.cards[2]:GetHeight()
    row.cards[2].head:Click()
    T.truthy(DUI.Notes.IsOpen("1.0"))
    T.truthy(row.cards[2]:GetHeight() > folded, "taller when open")
end)

T.test("/dui notes opens the page and marks it read", function()
    local DUI = stub.Load()
    DUI.DB.Root().notesSeen = "0.0.1"
    DUI.RunCommand("notes")
    T.eq(DUI.OptionsPanel.Current(), "patchnotes")
    T.falsy(DUI.Notes.IsNew())
end)

T.test("What's new says NEW, breathing, until its page is opened", function()
    local DUI = stub.Load()
    DUI.DB.Root().notesSeen = "0.0.1"
    local Panel = DUI.OptionsPanel
    Panel.Show("home")
    local b = Panel.GroupButton("news")
    T.truthy(b.tag:IsShown(), "NEW tag shown")
    T.eq(b.tag:GetText(), "NEW")
    T.truthy(b.pulse:IsPlaying(), "pulsing")
    -- Stepped by the motion kit, never an alpha animation group.
    for _ = 1, 10 do stub.RunOnUpdate(DUI.Motion.Driver(), 1 / 30) end
    T.truthy(b.tag:GetAlpha() < 1, "the tag breathes")
    b:GetScript("OnClick")(b)
    T.eq(Panel.Current(), "patchnotes")
    T.falsy(b.tag:IsShown(), "tag gone once read")
    T.falsy(b.pulse:IsPlaying(), "pulse stopped")
    Panel.Show("home")
    T.falsy(b.tag:IsShown(), "and stays gone")
end)

T.test("groups without a badge get no NEW tag", function()
    local DUI = stub.Load()
    DUI.OptionsPanel.Show("home")
    T.isnil(DUI.OptionsPanel.GroupButton("home").tag)
    T.isnil(DUI.OptionsPanel.GroupButton("look").tag)
end)

T.test("the changelog is rendered from the notes", function()
    local CL = dofile("tools/changelog.lua")
    local text = CL.Render({
        { version = "Unreleased", fixed = { { "Chat", "A fix" } } },
        { version = "1.0", date = "2026-09-01", summary = "First.",
          fixed = { { "Core", "B" } }, new = { { "Bags", "A" } } },
    })
    T.eq(text, table.concat({
        "# DaylightUI 1.0", "", "First.", "", "## New", "- Bags: A", "", "## Fixed", "- Core: B", "",
    }, "\n"))
    T.eq(#CL.Load("PatchNotes.lua"), #stub.Load().PatchNotes)
end)

-- From 3.1 on every line says whose game it is for, and each game gets its own part.
local GAMES = {
    { version = "3.2", date = "2027-01-01", summary = "Two games.",
      new = { { "Vendors", "Shared new", "both" }, { "Boss frames", "Retail new", "retail" }, { "Bars", "Forever new", "forever" } },
      fixed = { { "Chat", "Forever fix", "forever" }, { "Bags", "Retail fix", "retail" } } },
    { version = "2.0", date = "2026-10-01", new = { { "Buffs", "Old thing" } } },
}

T.test("a line from 3.1 on must say its game, older ones needn't", function()
    local DUI = stub.Load()
    local function errs(version, line) return #DUI.Notes.Validate({ { version = version, new = { line } } }) end
    T.eq(errs("3.0.5", { "Chat", "A" }), 0, "older notes stay as they are")
    T.eq(errs("3.1", { "Chat", "A" }), 1, "no game")
    T.eq(errs("Unreleased", { "Chat", "A" }), 1, "no game on a coming line")
    T.eq(errs("3.1", { "Chat", "A", "Retail" }), 1, "a word that isn't a game")
    for _, game in ipairs({ "retail", "forever", "both" }) do T.eq(errs("3.1", { "Chat", "A", game }), 0, game) end
end)

T.test("the page groups a version's lines by game: retail, Forever, both", function()
    local DUI = stub.Load()
    DUI.PatchNotes = GAMES
    DUI.OptionsPanel.Show("patchnotes")
    local card = DUI.Notes.row.cards[1]
    local heads, lines = {}, {}
    for _, h in ipairs(card.games) do if h:IsShown() then heads[#heads + 1] = h.text:GetText() end end
    for _, l in ipairs(card.lines) do if l:IsShown() then lines[#lines + 1] = l.text:GetText() end end
    T.eq(table.concat(heads, ","), "Retail only,Forever only,Both games")
    T.eq(table.concat(lines, ","), "Retail new,Retail fix,Forever new,Forever fix,Shared new")
    -- An older version has no headings, also in a card that had them.
    DUI.PatchNotes = { GAMES[2] }
    DUI.OptionsPanel.Refresh()
    for _, h in ipairs(card.games) do T.falsy(h:IsShown(), "no heading on older notes") end
end)

T.test("a game with no lines gets no heading", function()
    local DUI = stub.Load()
    DUI.PatchNotes = { { version = "3.2", fixed = { { "Chat", "A", "forever" } } } }
    DUI.OptionsPanel.Show("patchnotes")
    local heads = {}
    for _, h in ipairs(DUI.Notes.row.cards[1].games) do if h:IsShown() then heads[#heads + 1] = h.text:GetText() end end
    T.eq(table.concat(heads, ","), "Forever only")
end)

T.test("the changelog groups the lines by game too", function()
    local text = dofile("tools/changelog.lua").Render(GAMES)
    T.eq(text, table.concat({
        "# DaylightUI 3.2", "", "Two games.", "",
        "## Retail only", "", "### New", "- Boss frames: Retail new", "", "### Fixed", "- Bags: Retail fix", "",
        "## Forever only", "", "### New", "- Bars: Forever new", "", "### Fixed", "- Chat: Forever fix", "",
        "## Both games", "", "### New", "- Vendors: Shared new", "",
        "# DaylightUI 2.0", "", "## New", "- Buffs: Old thing", "",
    }, "\n"))
end)
