-- Headless test runner. From the repo root:
--   luajit tests/run.lua          run everything but the slow sweeps, one file at a time
--   luajit tests/run.lua style    run only test files whose name contains "style"
--   luajit tests/run.lua --par    every file at once in its own process, minus the slow sweeps
--   luajit tests/run.lua --par --all   the same with the sweeps, before a release
--                                 (about 18 minutes on 4 cores: past a 10-minute command limit, so run it in the background)
--   luajit tests/run.lua --par style   the files whose name contains "style", sweeps included
--   luajit tests/run.lua --par --only test_a test_b   exactly these files (tools/affected.py picks them)

-- One slot of --par. It takes test files until none are left, each in its own
-- process. A file is claimed by renaming its ticket, so only one worker can win it.
-- The dot printed after each file fails once the runner is gone, so a stopped run
-- doesn't carry on through the whole list unseen.
-- On Windows each file also holds one of a set of named mutexes, one per slot of
-- --par, shared by every run on the machine. That way several runs at once never
-- go past that many tests in flight (three runs of 14 each kept the CPU at 100%
-- with the game open). Waiting takes no CPU, and the system frees the mutex of a
-- process that dies. Elsewhere only the run's own workers limit it.
local WINDOWS = package.config:sub(1, 1) == "\\"

-- Three slots per eight logical cores: 6 on a 16-thread PC. One per physical core
-- swamped the PC with the game open; full runs queue (see --par below), so these
-- slots are shared by one full run and the small runs of other sessions at most.
-- Off Windows (GitHub, cloud machines) nobody is playing on it: every core works.
local function slotCount()
    if not WINDOWS then
        local h = io.popen("nproc 2>/dev/null")
        local cores = h and tonumber(h:read("*l") or "")
        if h then h:close() end
        return math.max(2, cores or 2)
    end
    local cores = tonumber(os.getenv("NUMBER_OF_PROCESSORS") or "") or 4
    return math.max(2, math.floor(cores * 3 / 8))
end

local winApi
local function win()
    if not winApi then
        winApi = require("ffi")
        winApi.cdef[[
            void *CreateMutexA(void *attrs, int owned, const char *name);
            uint32_t WaitForSingleObject(void *handle, uint32_t ms);
            uint32_t WaitForMultipleObjects(uint32_t count, void *const *handles, int all, uint32_t ms);
            int ReleaseMutex(void *handle);
            void *GetCurrentProcess(void);
            int GetProcessTimes(void *process, uint64_t *created, uint64_t *exited, uint64_t *kernel, uint64_t *user);
        ]]
    end
    return winApi
end

-- CPU seconds this process has used. On Windows os.clock counts wall time, which
-- grows with whatever else the PC is doing, so ask the system for the real figure.
local function cpuSeconds()
    if not WINDOWS then return os.clock() end
    local ffi = win()
    local t = ffi.new("uint64_t[4]")
    ffi.C.GetProcessTimes(ffi.C.GetCurrentProcess(), t, t + 1, t + 2, t + 3)
    return tonumber(t[2] + t[3]) / 1e7
end

-- A file over this many CPU seconds fails a --par run. Split a big file, or move
-- an every-combination sweep into SLOW: one file runs on one core, so the biggest
-- file sets how long the whole run takes, and slow files crept in unseen before.
-- Cloud machines get twice that: the same file can take half as long again there
-- from one run to the next.
local FILE_BUDGET = WINDOWS and 60 or 120

if arg and arg[1] == "--worker" then
    local base = arg[2]
    local takeSlot, freeSlot = function() end, function() end
    if WINDOWS then
        local ffi = win()
        local count = slotCount()
        local handles = ffi.new("void *[?]", count)
        for i = 1, count do handles[i - 1] = ffi.C.CreateMutexA(nil, 0, "Local\\DaylightUI_tests_" .. i) end
        local held
        takeSlot = function()
            local r = ffi.C.WaitForMultipleObjects(count, handles, 0, 0xFFFFFFFF)
            held = r < 0x100 and handles[r % 0x80] or nil   -- 0x80 and up means its last owner died
        end
        freeSlot = function()
            if held then ffi.C.ReleaseMutex(held) end
            held = nil
        end
    end
    for file in io.lines(base .. ".jobs") do
        local ticket = base .. "." .. file
        takeSlot()
        if os.rename(ticket, ticket .. ".run") then
            local h = io.popen("luajit tests/run.lua --one " .. file .. " 2>&1")
            local out = h:read("*a")
            h:close()
            freeSlot()
            local fh = assert(io.open(ticket .. ".out", "wb"))
            fh:write(out)
            fh:close()
            os.remove(ticket .. ".run")
            if not (io.write(".") and io.flush()) then break end
        else
            freeSlot()
        end
    end
    os.exit(0)
end

-- The collector runs later than its default of 200: 15% less CPU across the suite
-- (1000 gained no more), at the cost of some memory.
collectgarbage("setpause", 400)

package.path = "./?.lua;./tests/?.lua;" .. package.path
require("stub")

local T = {}
_G.T = T

local function fmt(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

function T.eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "eq", fmt(expected), fmt(actual)), 2)
    end
end
function T.near(actual, expected, tol, msg)
    if type(actual) ~= "number" or math.abs(actual - expected) > (tol or 1e-6) then
        error(string.format("%s: expected ~%s, got %s", msg or "near", fmt(expected), fmt(actual)), 2)
    end
end
-- Compares two colors given as {r, g, b} tables, channel by channel.
function T.rgb(actual, expected, msg)
    for i, ch in ipairs({ "r", "g", "b" }) do
        T.near(actual[i], expected[i], 1e-6, (msg or "rgb") .. " " .. ch)
    end
end
function T.truthy(v, msg) if not v then error((msg or "truthy") .. ": got " .. fmt(v), 2) end end
function T.falsy(v, msg) if v then error((msg or "falsy") .. ": got " .. fmt(v), 2) end end
function T.isnil(v, msg) if v ~= nil then error((msg or "isnil") .. ": got " .. fmt(v), 2) end end
function T.errors(fn, msg) if pcall(fn) then error((msg or "errors") .. ": expected an error", 2) end end
function T.noerror(fn, msg)
    local ok, err = pcall(fn)
    if not ok then error(string.format("%s: unexpected error: %s", msg or "noerror", tostring(err)), 2) end
end

local function deepEq(a, b, path)
    if type(a) ~= type(b) then return false, path .. ": type " .. type(a) .. " vs " .. type(b) end
    if type(a) ~= "table" then
        if a ~= b then return false, path .. ": " .. fmt(a) .. " vs " .. fmt(b) end
        return true
    end
    for k, v in pairs(a) do
        local ok, why = deepEq(v, b[k], path .. "." .. tostring(k))
        if not ok then return false, why end
    end
    for k in pairs(b) do
        if a[k] == nil then return false, path .. "." .. tostring(k) .. ": missing in actual" end
    end
    return true
end
function T.deq(actual, expected, msg)
    local ok, why = deepEq(actual, expected, msg or "deq")
    if not ok then error(why, 2) end
end
function T.count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local tests = {}
function T.test(name, fn) tests[#tests + 1] = { name = name, fn = fn } end

-- The dev tools (DaylightUI_Dev) and local notes aren't in the public repo.
-- Tests that need the dev tools register with T.devtest and are left out without them.
local function exists(p) local f = io.open(p, "r"); if f then f:close() end; return f ~= nil end
T.dev = exists("DaylightUI_Dev/DaylightUI_Dev.toc")
T.docs = exists("docs/cheatsheet.md")
function T.devtest(name, fn) if T.dev then T.test(name, fn) end end

local TEST_FILES = {
    "test_retail_inspect",
    "test_core", "test_db", "test_pixel", "test_motion", "test_barfx", "test_barfx_soft", "test_barfx_pixel", "test_barfx_daybreak", "test_interrupt_speed", "test_style_speed", "test_uf_speed", "test_uf_speed2", "test_login_speed", "test_book_speed", "test_character_speed", "test_craft_speed", "test_buffs_speed", "test_plates_speed", "test_bosstimeline_speed", "test_bags_speed", "test_tooltip_speed", "test_skins_speed2", "test_qol_speed", "test_guild_speed", "test_motion_speed", "test_infopanel_speed", "test_quests_speed", "test_cdm_speed", "test_ab_speed", "test_skins_speed", "test_gamepad_legend", "test_feel", "test_pad", "test_pad_invite", "test_windows", "test_controls_mogul", "test_sound", "test_style", "test_border_colors", "test_gilt", "test_gilt_settings", "test_gilt_parts", "test_gilt_ask", "test_glow", "test_glow_fight", "test_glow_parts", "test_glow_options", "test_damagetext", "test_combattext", "test_tips", "test_gradients", "test_movers", "test_gamemovers", "test_options", "test_optionsui", "test_options_groups", "test_options_pieces", "test_options_rail", "test_options_page", "test_options_search", "test_options_pages3", "test_options_home", "test_options_words", "test_options_bars", "test_options_motion", "test_options_controller", "test_home_narrow", "test_samplestrip", "test_tooltip_layout", "test_gamemenu",
    "test_unitframes", "test_heallook", "test_castbar", "test_castfade", "test_swing", "test_strata", "test_layers", "test_auras", "test_target_cure", "test_icon_borders", "test_player_auras", "test_spots", "test_auragroups", "test_aura_lists", "test_indicators", "test_bg_auras", "test_texts", "test_looks", "test_combo", "test_personal", "test_dots", "test_dots_frames", "test_happiness", "test_druidbars", "test_colors", "test_portraits", "test_portraits_socket", "test_npc_icons", "test_portrait_icons", "test_spec_upgrade", "test_retail_portraits", "test_portrait_looks", "test_arrive", "test_ribbon", "test_ribbon_sweep", "test_testmode", "test_pagesample", "test_testbox", "test_party", "test_party_pets", "test_party_targets", "test_party_casts", "test_arena", "test_raid", "test_raid_pets", "test_group_reveal", "test_leader", "test_clickcast", "test_clickcast_sync", "test_ping", "test_group", "test_group_sweep", "test_privateauras", "test_blizzard", "test_units", "test_secrets", "test_actionbars", "test_bars", "test_flyouts", "test_totem_sets", "test_padskin", "test_padbars", "test_padbars_options", "test_padextra", "test_padhud", "test_padwheel", "test_padrolls", "test_gamecode", "test_cdm", "test_cdm_more", "test_cdm_import", "test_cdm_tether", "test_cdm_panel", "test_cdm_switch", "test_cdm_game", "test_cdm_restyle", "test_infopanel", "test_xporbs", "test_meters", "test_tracker", "test_datatexts", "test_maptrack",
    "test_buffs_categories", "test_buffs_data", "test_buffs_classify", "test_buffs_spells", "test_buffs_layout", "test_buffs", "test_buffs_reminder", "test_buffs_reminder_fight", "test_buffs_reminder_self", "test_buffs_reminder_look", "test_buffs_reminder_items", "test_buffs_reminder_picker", "test_tooltip", "test_tooltip_rich", "test_distance", "test_procs_look", "test_procs_options", "test_procs_data", "test_procs", "test_procs_aura", "test_qol", "test_afk", "test_flight", "test_lootfeed", "test_levelup", "test_zonetitle", "test_repbanner", "test_campfire", "test_lastlight", "test_battleground", "test_nameplates", "test_nameplates_late", "test_nameplate_sample", "test_nameplate_more", "test_nameplates_tickets", "test_platefix", "test_worldwatch", "test_skins", "test_maplevels", "test_mapopen","test_rolls", "test_addonskins", "test_hekili", "test_chat", "test_chat_reports", "test_profiles", "test_special", "test_screenfit", "test_playarea", "test_release_moves", "test_plugins", "test_plugin_quarantine", "test_api", "test_api_frames", "test_api_promise", "test_api_windows", "test_api_paint", "test_api_paint_more", "test_api_styles", "test_api_themes", "test_api_palette", "test_api_parity", "test_api_castbar", "test_api_unitparts", "test_api_group_reskin", "test_api_plates", "test_api_bars", "test_api_info", "test_api_more", "test_api_chat", "test_api_icons", "test_icon_row", "test_api_whole", "test_api_hooks", "test_api_texts", "test_api_quests", "test_api_defaults", "test_api_procs", "test_api_motion", "test_api_specicons", "test_installer", "test_clashes", "test_tour", "test_welcome", "test_installer_looks", "test_patchnotes", "test_fade", "test_media", "test_bags", "test_bags_groups", "test_bags_more", "test_bags_views", "test_bags_shelf", "test_bags_tickets", "test_bags_tipcounts", "test_bag_reports", "test_bags_game", "test_guards", "test_locked", "test_hostile_bg", "test_hostile_fight", "test_hostile_party", "test_hostile_testmode", "test_quests", "test_watchdog", "test_quest_progress", "test_questnav", "test_questie_bridge", "test_towns", "test_givertips", "test_journal", "test_character", "test_character_pet", "test_inspect", "test_inspect_stats", "test_craft", "test_craft_profit", "test_craft_game", "test_lfg", "test_lfg_rows", "test_lfg_say", "test_lfg_order", "test_lfg_filters", "test_lfg_whispers", "test_lfg_lookup", "test_lfg_retail_window", "test_lfg_retail_queue", "test_lfg_retail_raid", "test_lfg_retail_find", "test_lfg_retail_filters", "test_lfg_retail_apply", "test_lfg_retail_form", "test_lfg_retail_applicants", "test_lfg_retail_raiderio", "test_lfg_retail_pvp", "test_lfg_retail_plunder", "test_lfg_retail_keys", "test_lfg_retail_extras", "test_lfg_retail_parity", "test_mailworld", "test_mail_ledger", "test_mail", "test_mail_postal", "test_mail_game", "test_mail_ledger_mogul", "test_ah", "test_ah_market", "test_ah_store", "test_ah_packed", "test_ah_items", "test_ah_scan", "test_ah_search", "test_ah_browse", "test_ah_buy", "test_ah_post", "test_ah_tooltip", "test_ah_window", "test_ah_swap_overlay", "test_ah_aside", "test_ah_buypage", "test_ah_sellpage", "test_ah_auctions", "test_social", "test_social_retail", "test_guild", "test_legacy", "test_achievements", "test_npc", "test_npc_trainer", "test_npc_repair", "test_npc_popups", "test_book", "test_book_talents", "test_book_spend", "test_book_spells", "test_book_training", "test_book_fight", "test_ptrbutton", "test_bugreport",
    "test_tooltip_spec", "test_specs", "test_character_addons", "test_bags_cd", "test_npc_pad", "test_panel_taint",
    "test_stub_reuse", "test_vehicle", "test_cast_target", "test_tile_info", "test_healer_mana", "test_plate_cues", "test_boss_timeline", "test_boss_warnings", "test_retail_load", "test_retail_empower", "test_retail_empower_more", "test_retail_bar_helpers", "test_retail_panel", "test_spec_choices", "test_qol_automations", "test_options_undo", "test_retail_names", "test_retail_cdm", "test_retail_windows", "test_retail_boxes", "test_retail_talkinghead", "test_retail_transmog", "test_retail_picks", "test_retail_character", "test_retail_gear", "test_retail_classes", "test_retail_data", "test_retail_travel", "test_retail_reminder", "test_retail_reminder_class", "test_retail_procs", "test_retail_plate_resources", "test_retail_setup", "test_retail_api", "test_retail_talents", "test_retail_loadouts", "test_retail_specs", "test_retail_spells", "test_retail_tracker", "test_retail_off_uf", "test_retail_boss", "test_retail_arena", "test_retail_resources", "test_retail_resources_cdm", "test_retail_resources_options", "test_retail_skyriding", "test_retail_off_ab", "test_retail_off_mods", "test_mogul_contract", "test_lag", "test_locale", "test_locale_draw1", "test_locale_draw2", "test_dev", "test_hygiene",
}
if T.docs then TEST_FILES[#TEST_FILES + 1] = "test_docs" end

-- Slow files: every-combination sweeps (group frames; every option of the frame
-- styles; every setting and event in a battleground, a fight, a keystone, test
-- mode), over half the suite's time. Skipped by a plain run and by --par;
-- included by --all, or when named.
local SLOW = { test_group = true, test_group_sweep = true, test_hostile_bg = true, test_hostile_fight = true,
               test_hostile_party = true, test_hostile_testmode = true, test_ribbon_sweep = true }

-- Each test loads the whole addon again, which is far more code than LuaJIT's
-- default cache for compiled code holds: it kept throwing the cache away and
-- compiling the same code again, about 40% of a file's time. The sweeps run the
-- same code long enough to gain from compiling, so they get a cache that holds it
-- all. The other files are quicker, and take less memory, with the compiler off.
local function tuneCompiler(file)
    if not jit then return end
    jit.opt.start("maxtrace=10000", "maxrecord=8000", "maxside=200", "sizemcode=256", "maxmcode=65536")
    if SLOW[file] then jit.on() else jit.off() end
end

local filter, all, par, one, only
for _, a in ipairs(arg or {}) do
    if a == "--all" then all = true
    elseif a == "--par" then par = true
    elseif a == "--one" then one = true
    elseif a == "--only" then only = {}
    elseif only then only[a] = true
    else filter = a end
end

local function onDisk(file)
    local fh = io.open("tests/" .. file .. ".lua")
    if fh then fh:close() end
    return fh ~= nil
end

local function wanted(file)
    if not onDisk(file) then return false end
    if one then return file == filter end
    if only then return only[file] == true end
    if filter then return string.find(file, filter, 1, true) ~= nil end
    return all or not SLOW[file]
end

-- Parallel: one child process per file, each run with --one, in slotCount() slots,
-- at low priority on Windows. All ~70 at once froze the PC and the game, and one
-- per physical core still swamped it, since low priority doesn't shield memory
-- (up to 3.4 GB a file). Each slot takes the next file when it's free; starting
-- them in list order instead left every other slot idle behind one slow file.
-- Results print in list order.
-- A full run (no file names given) waits in line for any other full run on the
-- machine to end, so one full run at a time gets the slots instead of several
-- sharing them and all finishing late.
if par then
    local jobs, skippedSlow = {}, {}
    for _, file in ipairs(TEST_FILES) do
        if wanted(file) then
            jobs[#jobs + 1] = { file = file }
        elseif SLOW[file] and not filter and not only and onDisk(file) then
            skippedSlow[#skippedSlow + 1] = file
        end
    end
    -- The sweeps go first: one started last would run on alone after the rest.
    local queue = {}
    for _, job in ipairs(jobs) do if SLOW[job.file] then queue[#queue + 1] = job end end
    for _, job in ipairs(jobs) do if not SLOW[job.file] then queue[#queue + 1] = job end end
    local windows = WINDOWS
    local pool = slotCount()
    if windows and not filter and not only then
        local ffi = win()
        -- Held until this run exits; the system frees it then, even after a crash.
        local lock = ffi.C.CreateMutexA(nil, 0, "Local\\DaylightUI_tests_full_run")
        if ffi.C.WaitForSingleObject(lock, 0) == 0x102 then
            io.write("Another full test run is going; waiting for it to finish...\n")
            io.flush()
            ffi.C.WaitForSingleObject(lock, 0xFFFFFFFF)
        end
    end
    -- Names unique to this run, since other runs may happen at the same time.
    local base = (os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp") .. "/dui_par_" .. os.time()
        .. "_" .. string.match(tostring({}), "%x+$")
    local function put(path, text)
        local fh = assert(io.open(path, "wb"))
        fh:write(text)
        fh:close()
    end
    local names = {}
    for i, job in ipairs(queue) do
        names[i] = job.file
        put(base .. "." .. job.file, "")
    end
    put(base .. ".jobs", table.concat(names, "\n") .. "\n")
    local workers = {}
    for i = 1, math.min(pool, #jobs) do
        local cmd = 'luajit tests/run.lua --worker "' .. base .. '" 2>&1'
        if windows then cmd = 'start "" /b /low /wait ' .. cmd end
        workers[i] = io.popen(cmd)
    end
    for _, h in ipairs(workers) do
        h:read("*a")
        h:close()
    end
    os.remove(base .. ".jobs")
    -- The failing files' output prints first and the summary last, so the end of
    -- the output (what a `tail` keeps) always holds the pass/fail count.
    local passed, failed, failures, failLines = 0, 0, {}, {}
    for _, job in ipairs(jobs) do
        local fh = io.open(base .. "." .. job.file .. ".out", "rb")
        local out = fh and fh:read("*a") or ""
        if fh then fh:close() end
        os.remove(base .. "." .. job.file .. ".out")
        local p, f = string.match(out, "(%d+) passed, (%d+) failed")
        job.cpu = tonumber(string.match(out, "\ncpu ([%d%.]+)")) or 0
        if not p then
            failed = failed + 1
            failures[#failures + 1] = job.file .. ": no result\n" .. out
            failLines[#failLines + 1] = string.format("FAIL %s (no result)\n", job.file)
        else
            passed, failed = passed + tonumber(p), failed + tonumber(f)
            -- Only failing files are named. A line per file was ~70 lines of noise.
            if tonumber(f) > 0 then
                failLines[#failLines + 1] = string.format("FAIL %s (%d of %d)\n", job.file, tonumber(f), tonumber(p) + tonumber(f))
                failures[#failures + 1] = out
            end
        end
    end
    local total, byCpu = 0, {}
    for i, job in ipairs(jobs) do
        total, byCpu[i] = total + job.cpu, job
        if job.cpu > FILE_BUDGET and not SLOW[job.file] then
            failed = failed + 1
            failLines[#failLines + 1] = string.format(
                "FAIL %s took %.0f CPU s, over the %d s a file may take: split it, or move its sweep into SLOW\n",
                job.file, job.cpu, FILE_BUDGET)
        end
    end
    table.sort(byCpu, function(a, b) return a.cpu > b.cpu end)
    local top = {}
    for i = 1, math.min(5, #byCpu) do top[i] = string.format("%s %.0f", byCpu[i].file, byCpu[i].cpu) end
    for _, f in ipairs(failures) do io.write("--- ", f, "\n\n") end
    io.write(string.format("CPU %.0f s in all; slowest files: %s\n", total, table.concat(top, ", ")))
    for _, line in ipairs(failLines) do io.write(line) end
    if #skippedSlow > 0 then io.write("(the ", #skippedSlow, " slow sweeps skipped: --par --all runs them)\n") end
    io.write(string.format("%d passed, %d failed (%d files, in parallel)\n", passed, failed, #jobs))
    os.exit(failed == 0 and 0 or 1)
end

-- One process runs every file here, so each file starts from the globals the first
-- one saw. Test files swap in their own GameTooltip, EventRegistry, C_* tables...,
-- and a later file would meet them (the game's ActionButton.lua then failed on a
-- GameTooltip with no GetOwner). --par needs none of this.
local baseline = {}
for k, v in pairs(_G) do baseline[k] = v end
local function restoreGlobals()
    for k in pairs(_G) do
        if baseline[k] == nil then _G[k] = nil end
    end
    for k, v in pairs(baseline) do
        if rawget(_G, k) ~= v then _G[k] = v end
    end
end

local passed, failed, failures = 0, 0, {}
local skipped = {}
for _, file in ipairs(TEST_FILES) do
    if wanted(file) then
        restoreGlobals()
        tuneCompiler(file)
        tests = {}
        local path = "tests/" .. file .. ".lua"
        local chunk, err = loadfile(path)
        if not chunk then
            failed = failed + 1
            failures[#failures + 1] = path .. ": " .. err
        else
            chunk()
            for _, t in ipairs(tests) do
                local ok, terr = xpcall(t.fn, debug.traceback)
                if ok then
                    passed = passed + 1
                else
                    failed = failed + 1
                    failures[#failures + 1] = file .. " / " .. t.name .. "\n" .. tostring(terr)
                    io.write("FAIL ", file, " / ", t.name, "\n")
                end
            end
            io.write(string.format("%-18s %d tests\n", file, #tests))
        end
    elseif SLOW[file] and not filter and not only and onDisk(file) then
        skipped[#skipped + 1] = file
    end
end

io.write(string.format("\n%d passed, %d failed\n", passed, failed))
if one then io.write(string.format("cpu %.1f\n", cpuSeconds())) end
if #skipped > 0 then io.write("skipped slow: ", table.concat(skipped, ", "), " (run with --par --all)\n") end
for _, f in ipairs(failures) do io.write("\n--- ", f, "\n") end
os.exit(failed == 0 and 0 or 1)
