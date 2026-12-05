-- ################################################################################################################################ --
-- #                                      RVGL Split-Screen Championship (Lua Mod)                                                # --
-- #   Requires: RVGL Build 23.1030a1 (win64) + RVGL Lua Modloader + CustomGuiUtility (custom_gui_utility.lua)                    # --
-- ################################################################################################################################ --

--@require custom_gui_utility.lua
--@priority 0

local draw_frame           = ml.get_shared_function("custom_gui_utility::draw_frame")
local draw_panel           = ml.get_shared_function("custom_gui_utility::draw_panel")
local draw_frame_text_box  = ml.get_shared_function("custom_gui_utility::draw_frame_text_box")
local draw_carbox_by_model = ml.get_shared_function("custom_gui_utility::draw_carbox_by_model")

-- ################################################################################################################################ --
-- USER-CONFIGURABLE SETTINGS
-- ################################################################################################################################ --

local MAX_LAPS_OVERRIDE = 50   -- Maximum selectable lap override in Pre-Start UI (RVGL supports 1..2147483647)

-- ################################################################################################################################ --
-- CONSTANTS & COMPATIBILITY WRAPPERS
-- ################################################################################################################################ --

local DATA_DIR          = "splitscreen_championship_data"
local POINT_SCHEMES_REL = "mods/" .. DATA_DIR .. "/point_schemes.txt"
local SAVE_VERSION      = 2

local KEY_RETURN   = 13
local KEY_ESCAPE   = 27
local KEY_KP_ENTER = 1073741912
local KEY_RIGHT    = 1073741903
local KEY_LEFT     = 1073741904
local KEY_DOWN     = 1073741905
local KEY_UP       = 1073741906

local SFX = {
    NAV     = 34,
    CONFIRM = 30,
    CANCEL  = 29,
    FANFARE = 4,
}

local FRAME_COLORS = {
    [0] = {  42,  59, 187 }, -- Blue
    [1] = { 177,  55,  61 }, -- Red
    [2] = { 230, 194,   0 }, -- Yellow
}

local PLAYER_COLORS = {
    [1] = "{55CCFF}", -- P1 Cyan
    [2] = "{FFCC44}", -- P2 Gold
    [3] = "{66FF77}", -- P3 Green
    [4] = "{FF7777}", -- P4 Redish
}

local PLAYER_RGB = {
    [1] = {  85, 204, 255 },
    [2] = { 255, 204,  68 },
    [3] = { 102, 255, 119 },
    [4] = { 255, 119, 119 },
}

local PODIUM_RANK_COLORS = {
    [1] = { rgb = { 255, 215,  55 }, hex = "{FFD737}" }, -- 1st: Gold
    [2] = { rgb = { 215, 228, 248 }, hex = "{D7E4F8}" }, -- 2nd: Silver
    [3] = { rgb = { 218, 138,  72 }, hex = "{DA8A48}" }, -- 3rd: Bronze
}
local DEFAULT_RANK_COLOR = { rgb = { 175, 180, 190 }, hex = "{AFB4BE}" } -- 4th+: Grey

local function get_standing_rank_color(rank)
    return PODIUM_RANK_COLORS[rank] or DEFAULT_RANK_COLOR
end

local CLOCKWORK_CARNAGE_RATING = -221

local DEFAULT_CLOCKWORK_FOLDERS = {
    wincar  = true,
    wincar2 = true,
    wincar3 = true,
    wincar4 = true,
}

local RATING_NAMES = {
    [CLOCKWORK_CARNAGE_RATING] = "Clockwork Carnage",
    [0] = "Rookie",
    [1] = "Amateur",
    [2] = "Advanced",
    [3] = "Semi-Pro",
    [4] = "Pro",
    [5] = "Super Pro",
}

local CPU_CLASS_MODES = {
    "CUP_CLASSES",
    "MATCH_PLAYERS",
    "WILDCARD",
    "RATING_ROOKIE",
    "RATING_AMATEUR",
    "RATING_ADVANCED",
    "RATING_SEMIPRO",
    "RATING_PRO",
    "RATING_SUPERPRO",
    "RATING_CLOCKWORK",
    "RATING_UFO",
    "RATING_TROLLEY",
}

local FORCED_CLASS_RATING = {
    RATING_ROOKIE   = 0,
    RATING_AMATEUR  = 1,
    RATING_ADVANCED = 2,
    RATING_SEMIPRO  = 3,
    RATING_PRO      = 4,
    RATING_SUPERPRO = 5,
}

local STOCK_MAX_MODEL_ID    = 27
local MAX_NATIVE_CARS       = 16
local MAX_TOTAL_CARS        = 30
local DEBOUNCE_SECONDS      = 0.60
local TALLY_TICK_SECONDS    = 0.30
local FADE_SECONDS          = 2.00
local FADE_TEXT_IN_SECONDS  = 0.50
local FADE_TEXT_OUT_SECONDS = 0.50

local function log_info(msg)
    ml.log("[splitscreen_championship] " .. tostring(msg))
end

local function get_gui_button_str_id(gui_id, button_id)
    if ml.get_gui_button_string_id then
        return ml.get_gui_button_string_id(gui_id, button_id)
    elseif ml.get_gui_button_text then
        return ml.get_gui_button_text(gui_id, button_id)
    end
    return nil
end

local function get_theme_rgb()
    local cid = ml.get_gui_color and ml.get_gui_color() or 0
    local c = FRAME_COLORS[cid] or FRAME_COLORS[0]
    return c[1], c[2], c[3]
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function safe_atan2(y, x)
    if math.atan2 then return math.atan2(y, x) end
    return math.atan(y, x)
end

local function trim(s)
    if not s then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function split_str(text, sep)
    local out = {}
    if not text or text == "" then return out end
    local pattern = "([^" .. sep .. "]+)"
    for part in text:gmatch(pattern) do
        out[#out + 1] = part
    end
    return out
end

local function sanitize_filename(name)
    if not name or name == "" then return "default" end
    local s = name:gsub("[^%w_%-]", "_")
    if s == "" then return "default" end
    return s
end

-- Sanitize diacritics for gfx/font.bmp sprite text so glyphs never render blank
local function sprite_safe(text)
    if not text then return "" end
    local map = {
        ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ł"] = "l", ["ń"] = "n",
        ["ó"] = "o", ["ś"] = "s", ["ź"] = "z", ["ż"] = "z",
        ["Ą"] = "A", ["Ć"] = "C", ["Ę"] = "E", ["Ł"] = "L", ["Ń"] = "N",
        ["Ó"] = "O", ["Ś"] = "S", ["Ź"] = "Z", ["Ż"] = "Z",
    }
    return (text:gsub("[\192-\255][\128-\191]*", function(ch)
        return map[ch] or ch
    end))
end

local function format_time(sec, is_estimated)
    if not sec or sec < 0 then return "--:--.---" end
    local mins = math.floor(sec / 60)
    local rem  = sec - (mins * 60)
    local s    = string.format("%02d:%06.3f", mins, rem)
    if is_estimated then
        return "~" .. s
    end
    return s
end

local function format_points_preview(pts)
    if not pts or #pts == 0 then return "0" end
    local max_n = math.min(#pts, 10)
    local parts = {}
    for i = 1, max_n do
        parts[#parts + 1] = tostring(pts[i] or 0)
    end
    local res = table.concat(parts, ",")
    if #pts > max_n then res = res .. ",..." end
    return res
end

local function is_accept_input(key, action)
    return key == KEY_RETURN or key == KEY_KP_ENTER or action == "FIRE"
end

local function is_back_input(key, action)
    return key == KEY_ESCAPE or action == "PAUSE"
end

local function is_up_input(key, action)
    return key == KEY_UP or action == "ACCELERATE"
end

local function is_down_input(key, action)
    return key == KEY_DOWN or action == "REVERSE"
end

local function is_left_input(key, action)
    return key == KEY_LEFT or action == "LEFT"
end

local function is_right_input(key, action)
    return key == KEY_RIGHT or action == "RIGHT"
end

local function ensure_gui_utility()
    if not draw_frame then draw_frame = ml.get_shared_function("custom_gui_utility::draw_frame") end
    if not draw_panel then draw_panel = ml.get_shared_function("custom_gui_utility::draw_panel") end
    if not draw_frame_text_box then draw_frame_text_box = ml.get_shared_function("custom_gui_utility::draw_frame_text_box") end
    if not draw_carbox_by_model then draw_carbox_by_model = ml.get_shared_function("custom_gui_utility::draw_carbox_by_model") end
    return draw_frame ~= nil and draw_panel ~= nil and draw_carbox_by_model ~= nil
end

local GAME_SPRITE_FONT_PATH       = "gfx/font.bmp"
local FALLBACK_TARGET_BASE_HEIGHT = 32.0 -- nominal pixel height of gfx/font.bmp at scale 1.0
local sprite_font_checked         = false
local sprite_font_available       = false
local fallback_text_scale_ratio   = nil

local function check_game_sprite_font()
    if sprite_font_checked then
        return sprite_font_available
    end
    sprite_font_checked = true
    local has_api  = (ml.draw_game_sprite_text ~= nil and ml.measure_game_sprite_text ~= nil)
    local has_file = (ml.file_exists ~= nil and ml.file_exists(GAME_SPRITE_FONT_PATH) == true)
    sprite_font_available = has_api and has_file
    if not sprite_font_available then
        log_info(string.format(
            "WARNING: '%s' was not found in the RVGL directory (commonly caused by RVGL Launcher packs/ layout instead of Standalone RVGL). Falling back to Modloader's built-in ml.draw_text() font so UI text stays visible.",
            GAME_SPRITE_FONT_PATH
        ))
    end
    return sprite_font_available
end

local function switch_to_fallback_text_font(reason)
    if sprite_font_available then
        sprite_font_available = false
        log_info(string.format(
            "WARNING: Game sprite font (%s) failed at runtime (%s). Falling back to built-in ml.draw_text() font.",
            GAME_SPRITE_FONT_PATH, tostring(reason or "unknown")
        ))
    end
end

local function get_fallback_text_scale_ratio()
    if fallback_text_scale_ratio ~= nil then
        return fallback_text_scale_ratio
    end
    local ratio = 1.0
    if ml.measure_text then
        local _, bh = ml.measure_text("Ag", 1.0)
        if type(bh) == "number" and bh > 0 then
            ratio = clamp(FALLBACK_TARGET_BASE_HEIGHT / bh, 0.25, 4.0)
        end
    end
    fallback_text_scale_ratio = ratio
    return ratio
end

local function measure_ui_text(text, scale)
    local sc = scale or 0.9
    if text == nil then return 0, 0 end
    local s = tostring(text)
    if s == "" then return 0, 0 end

    if check_game_sprite_font() then
        local tw, th = ml.measure_game_sprite_text(s, sc)
        if type(tw) == "number" and tw > 0 then
            return tw, th or (FALLBACK_TARGET_BASE_HEIGHT * sc)
        end
        local plain = s:gsub("{%x%x%x%x%x%x}", ""):gsub("%s+", "")
        if plain ~= "" then
            switch_to_fallback_text_font("measure_game_sprite_text returned 0")
        else
            return 0, th or (FALLBACK_TARGET_BASE_HEIGHT * sc)
        end
    end

    local eff_sc = sc * get_fallback_text_scale_ratio()
    if ml.measure_text then
        local tw, th = ml.measure_text(s, eff_sc)
        if type(tw) == "number" then
            return tw, th or (FALLBACK_TARGET_BASE_HEIGHT * sc)
        end
    end
    local plain_len = #(s:gsub("{%x%x%x%x%x%x}", ""))
    return plain_len * 10 * eff_sc, FALLBACK_TARGET_BASE_HEIGHT * sc
end

local function draw_ui_text(x, y, text, r, g, b, a, scale)
    if text == nil then return end
    local s = tostring(text)
    if s == "" then return end
    local sc = scale or 0.9
    if check_game_sprite_font() then
        ml.draw_game_sprite_text(x, y, s, r or 255, g or 255, b or 255, a or 255, sc)
    elseif ml.draw_text then
        local eff_sc = sc * get_fallback_text_scale_ratio()
        ml.draw_text(x, y, s, r or 255, g or 255, b or 255, a or 255, eff_sc)
    end
end

-- ################################################################################################################################ --
-- MODULE 1: LOCALE
-- ################################################################################################################################ --

local Locale = {}

local STRINGS = {
    English = {
        missing_util       = "Split-Screen Championship requires CustomGuiUtility!",
        cup_missing_tracks = "Cup unavailable - missing track(s): %s",
        resume_caption     = "Resume %s (Stage %d/%d)?",
        resume_yes         = "Resume",
        resume_no          = "New Cup",
        mismatch_line1     = "Saved Championship requires %d players!",
        mismatch_line2     = "Current split-screen players: %d.",
        mismatch_line3     = "Select %d players in Split-Screen menu to resume.",
        skip_track_native  = "Skip Track",
        skip_caption       = "Skip this track? All racers get 0 points.",
        yes                = "Yes",
        no                 = "No",
        prestart_title     = "CHAMPIONSHIP SETUP",
        cup_summary        = "CUP SUMMARY",
        stages_header      = "TRACKS (%d)",
        players_header     = "PLAYERS",
        settings_header    = "CHAMPIONSHIP RULES",
        opt_cpus           = "CPU Opponents",
        opt_laps           = "Laps",
        opt_points         = "Point System",
        opt_pickups        = "Pickups",
        opt_cpu_class      = "CPU Car Class",
        opt_cpu_pool       = "CPU Car Pool",
        opt_start          = "START CHAMPIONSHIP",
        val_cup_default    = "Cup Default",
        val_per_stage      = "Cup Default (Per Stage)",
        val_on             = "ON",
        val_off            = "OFF",
        cls_cup            = "Cup Classes",
        cls_players        = "Match Players",
        cls_wildcard       = "Any Rating (Wildcard)",
        cls_rookie         = "Rookie",
        cls_amateur        = "Amateur",
        cls_advanced       = "Advanced",
        cls_semipro        = "Semi-Pro",
        cls_pro            = "Pro",
        cls_superpro       = "Super Pro",
        cls_clockwork      = "Clockwork Carnage",
        cls_ufo            = "Ufo",
        cls_trolley        = "Trolley",
        pool_stock         = "Stock Only",
        pool_custom        = "Stock + Custom",
        badge_normal_dir   = "[NORMAL DIR]",
        note_normal_dir    = "Note: Mirrored/Reversed stages run in Normal direction.",
        -- Update hint text to reflect Esc returning to Difficulty/Setup
        prestart_hint      = "UP/DOWN: Select | LEFT/RIGHT: Change | ENTER/FIRE: Start | ESC: Back to Setup",
        wait_cpus_prompt   = "Press ENTER / FIRE to finish CPUs & view Cup Standings",
        wait_all_prompt    = "All racers finished! Press ENTER / FIRE for Cup Standings",
        stage_header       = "STAGE %d / %d - %s",
        stage_final_banner = "FINAL STAGE - CHAMPIONSHIP COMPLETE!",
        stage_skipped      = "TRACK SKIPPED (+0 PTS TO ALL)",
        col_pos            = "#",
        col_racer          = "RACER",
        col_race           = "RACE",
        col_time           = "TIME",
        col_pts            = "PTS",
        col_add            = "+PTS",
        col_wins           = "W",
        prompt_award       = "Press ENTER / FIRE to award points",
        prompt_tallying    = "Awarding points... (Press ENTER / FIRE to finish)",
        prompt_next_track  = "Press ENTER / FIRE for Next Track: %s",
        prompt_to_podium   = "Press ENTER / FIRE for Final Podium",
        loading_next_track = "NEXT TRACK: %s",
        loading_podium     = "PREPARING FINAL PODIUM...",
        podium_title       = "CHAMPIONSHIP COMPLETE!",
        podium_champion    = "CHAMPION: %s",
        podium_hint        = "Press ENTER / FIRE to return to Main Menu",
        podium_hint_scroll = "UP/DOWN: Scroll (%d-%d / %d) | ENTER / FIRE: Main Menu",
        scroll_hint        = "UP/DOWN: Scroll (%d-%d / %d)",
        place_1st          = "1ST",
        place_2nd          = "2ND",
        place_3rd          = "3RD",
        pts_short          = "pts",
        wins_short         = "wins",
        laps_short         = "%dL",
        cars_total_fmt     = "%d (%d total)",
        scheme_cup         = "Cup Default",
        scheme_classic     = "Classic Re-Volt",
        scheme_extended    = "Extended 12-Car",
        scheme_extended_20 = "Extended 20-Car",
        scheme_f1          = "F1-Style",
    },
    Polski = {
        missing_util       = "Split-Screen Championship wymaga CustomGuiUtility!",
        cup_missing_tracks = "Puchar niedostepny - brakujace tory: %s",
        resume_caption     = "Wznowic %s (Etap %d/%d)?",
        resume_yes         = "Wznow",
        resume_no          = "Nowy puchar",
        mismatch_line1     = "Zapisany puchar wymaga %d graczy!",
        mismatch_line2     = "Aktualna liczba graczy: %d.",
        mismatch_line3     = "Wybierz %d graczy w menu Split-Screen aby wznowic.",
        skip_track_native  = "Pomin tor",
        skip_caption       = "Pominac ten tor? Wszyscy otrzymaja 0 pkt.",
        yes                = "Tak",
        no                 = "Nie",
        prestart_title     = "USTAWIENIA MISTRZOSTW",
        cup_summary        = "PODSUMOWANIE PUCHARU",
        stages_header      = "TORY (%d)",
        players_header     = "GRACZE",
        settings_header    = "ZASADY MISTRZOSTW",
        opt_cpus           = "Przeciwnicy CPU",
        opt_laps           = "Okrazenia",
        opt_points         = "System punktacji",
        opt_pickups        = "Bronie (Pickups)",
        opt_cpu_class      = "Klasa aut CPU",
        opt_cpu_pool       = "Pula aut CPU",
        opt_start          = "ROZPOCZNIJ MISTRZOSTWA",
        val_cup_default    = "Domyslne pucharu",
        val_per_stage      = "Domyslne (wg toru)",
        val_on             = "WLACZONE",
        val_off            = "WYLACZONE",
        cls_cup            = "Klasy pucharu",
        cls_players        = "Dopasuj do graczy",
        cls_wildcard       = "Dowolna klasa",
        cls_rookie         = "Rookie",
        cls_amateur        = "Amateur",
        cls_advanced       = "Advanced",
        cls_semipro        = "Semi-Pro",
        cls_pro            = "Pro",
        cls_superpro       = "Super Pro",
        cls_clockwork      = "Clockwork Carnage",
        cls_ufo            = "Ufo",
        cls_trolley        = "Trolley",
        pool_stock         = "Tylko oryginalne",
        pool_custom        = "Oryginalne + Custom",
        badge_normal_dir   = "[NORMALNY KIER.]",
        note_normal_dir    = "Uwaga: Tory lustrzane/odwrocone jada w normalnym kierunku.",
        prestart_hint      = "GORA/DOL: Wybor | LEWO/PRAWO: Zmien | ENTER/FIRE: Start | ESC: Powrot do wyboru",
        wait_cpus_prompt   = "Nacisnij ENTER / FIRE aby zakonczyc CPU i pokazac tabele",
        wait_all_prompt    = "Wszyscy na mecie! Nacisnij ENTER / FIRE aby pokazac tabele",
        stage_header       = "ETAP %d / %d - %s",
        stage_final_banner = "OSTATNI ETAP - KONIEC MISTRZOSTW!",
        stage_skipped      = "TOR POMINIETY (+0 PKT DLA WSZYSTKICH)",
        col_pos            = "#",
        col_racer          = "ZAWODNIK",
        col_race           = "WYSC.",
        col_time           = "CZAS",
        col_pts            = "PKT",
        col_add            = "+PKT",
        col_wins           = "W",
        prompt_award       = "Nacisnij ENTER / FIRE aby przyznac punkty",
        prompt_tallying    = "Naliczanie punktow... (ENTER / FIRE aby pominac)",
        prompt_next_track  = "Nacisnij ENTER / FIRE - Nastepny tor: %s",
        prompt_to_podium   = "Nacisnij ENTER / FIRE - Podium koncowe",
        loading_next_track = "NASTEPNY TOR: %s",
        loading_podium     = "PRZYGOTOWYWANIE PODIUM...",
        podium_title       = "MISTRZOSTWA ZAKONCZONE!",
        podium_champion    = "MISTRZ: %s",
        podium_hint        = "Nacisnij ENTER / FIRE aby wrocic do menu glownego",
        podium_hint_scroll = "GORA/DOL: Przewijaj (%d-%d / %d) | ENTER / FIRE: Menu glowne",
        scroll_hint        = "GORA/DOL: Przewijaj (%d-%d / %d)",
        place_1st          = "1.",
        place_2nd          = "2.",
        place_3rd          = "3.",
        pts_short          = "pkt",
        wins_short         = "wygr.",
        laps_short         = "%d okr.",
        cars_total_fmt     = "%d (%d aut)",
        scheme_cup         = "Domyslny pucharu",
        scheme_classic     = "Klasyczny Re-Volt",
        scheme_extended    = "Rozszerzony (12 aut)",
        scheme_extended_20 = "Rozszerzony (20 aut)",
        scheme_f1          = "Styl F1",
    },
}

function Locale.t(key, ...)
    local lang = ml.get_game_language and ml.get_game_language() or "English"
    local dict = STRINGS[lang] or STRINGS.English
    local tmpl = dict[key] or STRINGS.English[key] or key
    if select("#", ...) > 0 then
        return string.format(tmpl, ...)
    end
    return tmpl
end

function Locale.ts(key, ...)
    return sprite_safe(Locale.t(key, ...))
end

-- ################################################################################################################################ --
-- MODULE 2: CUP PARSER & VALIDATION
-- ################################################################################################################################ --

local CupParser = {}

local function build_level_folder_map()
    local map = {}
    local total = ml.get_total_levels_count() or 0
    for lid = 0, total - 1 do
        local f = ml.get_level_folder(lid)
        if f and f ~= "" then
            map[string.lower(f)] = lid
        end
    end
    return map
end

local function find_cup_txt_path(cup_folder)
    if not cup_folder or cup_folder == "" then return nil end
    local direct = "cups/" .. cup_folder .. ".txt"
    if ml.file_exists(direct) then return direct end
    local files = ml.list_files("cups")
    if not files then return nil end
    local target = string.lower(cup_folder) .. ".txt"
    for _, fname in ipairs(files) do
        if string.lower(fname) == target then
            return "cups/" .. fname
        end
    end
    return nil
end

local function parse_int_list(str)
    local out = {}
    if not str then return out end
    for num in str:gmatch("%-?%d+") do
        out[#out + 1] = tonumber(num)
    end
    return out
end

local function get_vanilla_cup_classes(cup_folder, cup_name)
    local key = string.lower((cup_folder or "") .. " " .. (cup_name or ""))
    if key:find("bronze", 1, true) then
        return { 7, 0, 0, 0, 0, 0 }
    elseif key:find("silver", 1, true) then
        return { 0, 7, 0, 0, 0, 0 }
    elseif key:find("gold", 1, true) then
        return { 0, 0, 4, 3, 0, 0 }
    elseif key:find("platinum", 1, true) then
        return { 0, 0, 0, 0, 7, 0 }
    end
    return nil
end

function CupParser.parse(cup_id)
    local name   = ml.get_championship_name(cup_id) or ("Cup #" .. tostring(cup_id))
    local folder = ml.get_championship_folder(cup_id) or ""
    local count  = ml.get_championship_stage_count(cup_id) or 0

    local folder_to_lid  = build_level_folder_map()
    local stages         = {}
    local missing_tracks = {}
    local missing_seen   = {}
    local has_special_dir = false

    local function add_missing(label)
        local key = string.lower(tostring(label))
        if not missing_seen[key] then
            missing_seen[key] = true
            missing_tracks[#missing_tracks + 1] = tostring(label)
        end
    end

    for s = 0, count - 1 do
        local info = ml.get_championship_stage_info(cup_id, s)
        local lid  = info and info.level_id or nil
        local lname = lid and lid >= 0 and ml.get_level_name(lid) or nil
        local lfold = lid and lid >= 0 and ml.get_level_folder(lid) or nil
        if not lid or lid < 0 or not lname or not lfold then
            add_missing("Stage " .. tostring(s + 1))
        else
            local mirrored = (info.mirrored == true)
            local reversed = (info.reversed == true)
            if mirrored or reversed then has_special_dir = true end
            stages[#stages + 1] = {
                level_id = lid,
                name     = lname,
                folder   = lfold,
                laps     = clamp(tonumber(info.laps) or 3, 1, math.max(99, MAX_LAPS_OVERRIDE)),
                mirrored = mirrored,
                reversed = reversed,
            }
        end
    end

    local num_cars = 8
    local points   = { 10, 6, 4, 3, 2, 1 }
    local classes  = get_vanilla_cup_classes(folder, name)
    local pickups  = true

    local txt_path = find_cup_txt_path(folder)
    if txt_path then
        local content = ml.read_file(txt_path)
        if content and content ~= "" then
            content = content:gsub("\r\n", "\n")
            for raw_line in content:gmatch("[^\n]+") do
                local line = trim(raw_line:gsub(";.*$", ""))
                if line ~= "" then
                    local key, rest = line:match("^(%S+)%s+(.+)$")
                    if key and rest then
                        local k = string.lower(key)
                        if k == "numcars" then
                            local n = tonumber(rest:match("%-?%d+"))
                            if n and n >= 1 then num_cars = clamp(n, 1, MAX_TOTAL_CARS) end
                        elseif k == "points" then
                            local list = parse_int_list(rest)
                            if #list > 0 then points = list end
                        elseif k == "classes" then
                            local list = parse_int_list(rest)
                            if #list >= 6 then
                                classes = { list[1], list[2], list[3], list[4], list[5], list[6] }
                            end
                        elseif k == "pickups" then
                            local r = string.lower(trim(rest))
                            if r == "false" or r == "0" or r == "off" or r == "no" then
                                pickups = false
                            elseif r == "true" or r == "1" or r == "on" or r == "yes" then
                                pickups = true
                            end
                        elseif k == "stage" then
                            -- Format: STAGE <idx> <track_folder> <laps> [mirrored] [reversed]
                            local _, track_folder = rest:match("^(%d+)%s+(%S+)")
                            if track_folder then
                                track_folder = track_folder:gsub('^"(.*)"$', "%1")
                                if not folder_to_lid[string.lower(track_folder)] then
                                    add_missing(track_folder)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local valid = (#stages > 0) and (#missing_tracks == 0)

    return {
        cup_id          = cup_id,
        name            = name,
        folder          = folder,
        stages          = stages,
        num_cars        = num_cars,
        points          = points,
        classes         = classes,
        pickups         = pickups,
        has_special_dir = has_special_dir,
        missing_tracks  = missing_tracks,
        valid           = valid,
    }
end

-- ################################################################################################################################ --
-- MODULE 3: POINT SCHEMES
-- ################################################################################################################################ --

local PointSchemes = {}

function PointSchemes.build_list(cup_points)
    local schemes = {
        { id = "CUP_DEFAULT", name = Locale.t("scheme_cup"),         points = cup_points or { 10, 6, 4, 3, 2, 1 } },
        { id = "CLASSIC",     name = Locale.t("scheme_classic"),     points = { 10, 6, 4, 3, 2, 1 } },
        { id = "EXTENDED_12", name = Locale.t("scheme_extended"),    points = { 15, 12, 10, 8, 6, 5, 4, 3, 2, 1 } },
        { id = "EXTENDED_20", name = Locale.t("scheme_extended_20"), points = { 25, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1 } },
        { id = "F1_STYLE",    name = Locale.t("scheme_f1"),          points = { 25, 18, 15, 12, 10, 8, 6, 4, 2, 1 } },
    }

    if ml.file_exists(POINT_SCHEMES_REL) then
        local text = ml.read_file(POINT_SCHEMES_REL)
        if text and text ~= "" then
            text = text:gsub("\r\n", "\n")
            local custom_idx = 0
            for raw in text:gmatch("[^\n]+") do
                local line = trim(raw)
                if line ~= "" and line:sub(1, 1) ~= "#" and line:sub(1, 1) ~= ";" and line:sub(1, 2) ~= "--" then
                    local sname, svals = line:match("^([^=]+)=(.+)$")
                    if sname and svals then
                        sname = trim(sname)
                        local pts = parse_int_list(svals)
                        if sname ~= "" and #pts > 0 then
                            custom_idx = custom_idx + 1
                            schemes[#schemes + 1] = {
                                id     = "CUSTOM_" .. tostring(custom_idx),
                                name   = sname,
                                points = pts,
                            }
                        end
                    end
                end
            end
        end
    end

    return schemes
end

-- ################################################################################################################################ --
-- MODULE 4: SETTINGS BACKUP & SAFE RESTORATION
-- ################################################################################################################################ --

local SettingsBackup = {
    saved_settings     = nil,
    cup_unlocks_cache  = nil,
    pause_str_backup   = nil,
    pause_override     = false,
    standings_override = false,
    podium_backup      = nil,
    track_sfx_muted    = false,
}

function SettingsBackup.capture_game_settings()
    if SettingsBackup.saved_settings then return end
    SettingsBackup.saved_settings = {
        laps            = ml.get_settings_laps and ml.get_settings_laps() or nil,
        cars            = ml.get_settings_cars and ml.get_settings_cars() or nil,
        pickups         = ml.is_settings_pickups_enabled and ml.is_settings_pickups_enabled() or nil,
        multiplayer_cpu = ml.is_settings_multiplayer_cpu_enabled and ml.is_settings_multiplayer_cpu_enabled() or nil,
        random_cars     = ml.is_random_cars_enabled and ml.is_random_cars_enabled() or nil,
        random_tracks   = ml.is_random_tracks_enabled and ml.is_random_tracks_enabled() or nil,
        screensaver     = ml.is_frontend_screensaver_enabled and ml.is_frontend_screensaver_enabled() or nil,
    }
end

function SettingsBackup.restore_game_settings(keep_screensaver_off)
    local s = SettingsBackup.saved_settings
    if not s then return end
    if s.laps ~= nil then ml.set_settings_laps(s.laps) end
    if s.cars ~= nil then ml.set_settings_cars(s.cars) end
    if s.pickups ~= nil then ml.enable_settings_pickups(s.pickups) end
    if s.multiplayer_cpu ~= nil then ml.enable_settings_multiplayer_cpu(s.multiplayer_cpu) end
    if s.random_cars ~= nil then ml.enable_random_cars(s.random_cars) end
    if s.random_tracks ~= nil then ml.enable_random_tracks(s.random_tracks) end
    if not keep_screensaver_off and s.screensaver ~= nil then
        ml.enable_frontend_screensaver(s.screensaver)
    end
    if not keep_screensaver_off then
        SettingsBackup.saved_settings = nil
    end
end

function SettingsBackup.apply_temp_cup_unlocks()
    if SettingsBackup.cup_unlocks_cache then return end
    local total = ml.get_total_championships_count() or 0
    local cache = {}
    for cid = 0, total - 1 do
        cache[cid] = ml.is_championship_unlocked(cid)
        local parsed = CupParser.parse(cid)
        if parsed.valid then
            ml.set_championship_unlocked(cid, true)
        else
            ml.set_championship_unlocked(cid, false)
            log_info(string.format("Keeping cup %d ('%s') locked due to missing tracks: %s",
                cid, parsed.name, table.concat(parsed.missing_tracks, ", ")))
        end
    end
    SettingsBackup.cup_unlocks_cache = cache
end

function SettingsBackup.restore_cup_unlocks()
    local cache = SettingsBackup.cup_unlocks_cache
    if not cache then return end
    for cid, was_unlocked in pairs(cache) do
        if was_unlocked ~= nil then
            ml.set_championship_unlocked(cid, was_unlocked)
        end
    end
    SettingsBackup.cup_unlocks_cache = nil
end

function SettingsBackup.restore_pause_patch()
    if SettingsBackup.pause_str_backup then
        local b = SettingsBackup.pause_str_backup
        ml.replace_string(b.string_id, b.original_text, 1)
        SettingsBackup.pause_str_backup = nil
    end
    if SettingsBackup.pause_override then
        ml.stop_gui_override()
        SettingsBackup.pause_override = false
    end
end

function SettingsBackup.set_track_sfx_muted(muted)
    if muted and not SettingsBackup.track_sfx_muted then
        ml.enable_gui_sound_type(3, false)
        SettingsBackup.track_sfx_muted = true
    elseif not muted and SettingsBackup.track_sfx_muted then
        ml.enable_gui_sound_type(3, true)
        SettingsBackup.track_sfx_muted = false
    end
end

function SettingsBackup.restore_podium_scene()
    local pb = SettingsBackup.podium_backup
    if not pb then return end
    if pb.trophy_obj_id then
        ml.delete_object(pb.trophy_obj_id)
    end
    if pb.wincars then
        for _, w in ipairs(pb.wincars) do
            if w.model_id ~= nil then ml.set_car_model(w.car_id, w.model_id) end
            if w.skin_id ~= nil then ml.set_car_skin(w.car_id, w.skin_id) end
            ml.refresh_car(w.car_id)
            if w.ox ~= nil then ml.set_car_body_rendering_offset(w.car_id, w.ox, w.oy, w.oz) end
            if w.x ~= nil then ml.set_car_pos(w.car_id, w.x, w.y, w.z) end
            if w.yaw ~= nil then ml.set_car_angles(w.car_id, w.yaw, w.pitch, w.roll) end
        end
    end
    if pb.prev_screensaver ~= nil then
        ml.enable_frontend_screensaver(pb.prev_screensaver)
    end
    SettingsBackup.podium_backup = nil
end

function SettingsBackup.set_standings_override(enabled)
    if enabled and not SettingsBackup.standings_override then
        ml.start_gui_override()
        SettingsBackup.standings_override = true
    elseif not enabled and SettingsBackup.standings_override then
        ml.stop_gui_override()
        SettingsBackup.standings_override = false
    end
end

function SettingsBackup.restore_all()
    SettingsBackup.restore_pause_patch()
    SettingsBackup.set_standings_override(false)
    SettingsBackup.restore_cup_unlocks()
    SettingsBackup.set_track_sfx_muted(false)
    SettingsBackup.restore_podium_scene()
    SettingsBackup.restore_game_settings(false)
end

-- ################################################################################################################################ --
-- CORE CHAMPIONSHIP STATE
-- ################################################################################################################################ --

local App = {
    -- State machine:
    -- IDLE | RESUME_PROMPT | SELECT_CUP | SELECT_DIFFICULTY | SELECT_NAMES | SELECT_CARS
    -- PRE_START_SETTINGS | STAGE_TRANSITION_FADE | LOADING_RACE | RACING | WAITING_FOR_CONFIRM
    -- POST_RACE_PRE_TALLY | POST_RACE_TALLYING | POST_RACE_FINAL
    -- RETURNING_TO_PODIUM | PODIUM_CEREMONY
    state = "IDLE",

    -- GUI 20 injection
    gui20_injected      = false,
    gui20_champ_btn_id  = nil,
    gui20_response_id   = -1,
    gui20_remember      = false,
    gui2_logged         = false,
    gui1_logged         = false,
    menu_stack_dirty    = false, -- true once Lua calls ml.open_gui(), cleared upon reaching GUI 0

    -- Active yes/no modal discriminator: "RESUME_SAVE" | "SKIP_TRACK" | nil
    active_yesno_mode   = nil,

    -- Setup data
    player_count        = 2,
    selected_cup_id     = 0,
    cup_data            = nil,
    difficulty          = 1,
    human_players       = {}, -- [1..N] = { player_id, name, model_id, skin_id }

    -- Pre-Start Settings cursor & options
    prestart_cursor     = 1,
    point_schemes       = {},
    opt_cpu_count       = 6,    -- 0 .. (MAX_TOTAL_CARS - player_count)
    opt_laps_override   = 0,    -- 0 = Cup Default (per stage), 1..MAX_LAPS_OVERRIDE = forced
    opt_scheme_idx      = 1,
    opt_pickups         = true,
    opt_cpu_class_idx          = 1,    -- 1=CUP_CLASSES, 2=MATCH_PLAYERS, 3=WILDCARD, 4..9=Rookie..Super Pro, 10=Clockwork Carnage, 11=Ufo, 12=Trolley
    opt_allow_custom           = false,
    has_superpro_cpu_cars      = false,
    has_clockwork_carnage_cars = false,
    ufo_model_id               = nil,
    trolley_model_id           = nil,

    -- Active Championship Runtime
    cup_name            = "",
    cup_folder          = "",
    stages              = {},   -- [1..M] = { level_id, name, folder, laps, mirrored, reversed }
    stage_index         = 1,    -- 1-based current stage
    active_points       = {},   -- [rank] = points
    point_scheme_name   = "",
    roster              = {},   -- [1..total_cars] = { slot, car_id, is_human, player_id, name, model_id, skin_id, points, wins, best_place, last_place }

    -- Per-race live tracking
    race_laps           = 3,
    race_processed      = false,
    race_finish_times   = {},   -- [car_id] = seconds captured at crossing
    race_finish_order   = {},   -- [car_id] = exact finish sequence (1,2,3...)
    race_finish_ranks   = {},   -- [car_id] = ml.get_car_ranking_position frozen at crossing
    race_finish_src     = {},   -- [car_id] = "lap_cb" | "poll" | "lock"
    race_finish_seq     = 0,
    race_max_zone       = 1,
    race_last_zone      = {},   -- [car_id] = valid_zone
    all_cars_finished   = false,

    -- Pause menu Skip Track tracking
    pause_skip_btn_idx  = -1,

    -- Post-race standings animation state
    input_unlock_time       = 0,
    last_stage_skipped      = false,
    standings_rows          = {},   -- animated row objects
    standings_scroll_row    = 0,    -- 0-based top visible row for >16-car scrollable standings
    standings_scroll_visual = 0,    -- smoothed pixel offset
    tally_timer             = 0,
    fade_timer              = 0,
    fade_source             = nil, -- "prestart" | "resume" | "standings"

    -- Podium animation state
    podium_is_3d            = false,
    podium_sorted           = {},
    podium_cids             = {},   -- { [1]=cid1st, [2]=cid2nd, [3]=cid3rd }
    podium_yaw              = 0,
    podium_cam              = nil,  -- { x, y, z, yaw, pitch, roll }
    podium_scroll_row       = 0,    -- 0-based top visible 2-col row for >16-car scrollable podium
    podium_scroll_visual    = 0,    -- smoothed pixel offset

    -- Pending resume save cache
    pending_save        = nil,
}

-- ################################################################################################################################ --
-- MODULE 5: ROSTER MANAGER & REVERSE GRID
-- ################################################################################################################################ --

local RosterManager = {}

function RosterManager.sort_standings_copy(roster)
    local copy = {}
    for i = 1, #roster do copy[i] = roster[i] end
    table.sort(copy, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        if a.wins ~= b.wins then return a.wins > b.wins end
        if a.best_place ~= b.best_place then return a.best_place < b.best_place end
        if a.last_place ~= b.last_place then return a.last_place < b.last_place end
        return a.slot < b.slot
    end)
    return copy
end

local CarCatalogCache = {
    total_models         = -1,
    has_superpro_cpu     = false,
    has_clockwork_rating = false,
    clockwork_custom     = {},
    clockwork_default    = {},
    clockwork_set        = {},
    ufo_model_id         = nil,
    trolley_model_id     = nil,
}

local function normalize_car_folder(folder)
    if not folder or folder == "" then return nil end
    local s = folder:gsub("\\", "/"):gsub("/+$", "")
    local leaf = s:match("([^/]+)$") or s
    return string.lower(leaf)
end

local function get_car_parameters_path(raw_folder)
    if not raw_folder or raw_folder == "" then return nil end
    local clean = raw_folder:gsub("\\", "/"):gsub("/+$", "")
    local lower = string.lower(clean)
    local base = (lower:sub(1, 5) == "cars/") and clean or ("cars/" .. clean)
    local p = base .. "/parameters.txt"
    if ml.file_exists(p) then return p end
    local leaf = normalize_car_folder(clean)
    if leaf then
        local p2 = "cars/" .. leaf .. "/parameters.txt"
        if ml.file_exists(p2) then return p2 end
    end
    return nil
end

local function read_car_param_rating(raw_folder)
    local path = get_car_parameters_path(raw_folder)
    if not path then return nil end
    local content = ml.read_file(path)
    if not content or content == "" then return nil end
    content = content:gsub("\r\n", "\n")
    for raw_line in content:gmatch("[^\n]+") do
        local line = trim(raw_line:gsub(";.*$", ""))
        if line ~= "" then
            local key, val = line:match("^(%S+)%s+(%-?%d+)")
            if key and string.lower(key) == "rating" then
                return tonumber(val)
            end
        end
    end
    return nil
end

local function ensure_car_catalog_scanned()
    local total_models = ml.get_total_car_models_count() or 0
    if CarCatalogCache.total_models == total_models then
        return CarCatalogCache
    end

    local has_superpro         = false
    local has_clockwork_rating = false
    local cw_custom            = {}
    local cw_default           = {}
    local cw_set               = {}
    local ufo_mid              = nil
    local trolley_mid          = nil

    for mid = 0, total_models - 1 do
        local api_rating = ml.get_car_model_rating(mid)
        if api_rating == 5 and ml.is_car_model_cpu_selectable(mid) == true then
            has_superpro = true
        end

        local raw_folder  = ml.get_car_folder_from_model and ml.get_car_folder_from_model(mid) or nil
        local norm_folder = normalize_car_folder(raw_folder)
        local is_def_cw   = (norm_folder ~= nil and DEFAULT_CLOCKWORK_FOLDERS[norm_folder] == true)

        if norm_folder == "ufo" and ufo_mid == nil then
            ufo_mid = mid
        elseif norm_folder == "trolley" and trolley_mid == nil then
            trolley_mid = mid
        end

        local is_cw_rating = (api_rating == CLOCKWORK_CARNAGE_RATING)
        if not is_cw_rating and raw_folder then
            -- Fallback to parameters.txt in case RVGL clamps negative custom ratings in memory
            local file_rating = read_car_param_rating(raw_folder)
            if file_rating == CLOCKWORK_CARNAGE_RATING then
                is_cw_rating = true
            end
        end

        if is_cw_rating then
            has_clockwork_rating = true
        end

        if is_def_cw then
            cw_default[#cw_default + 1] = mid
            cw_set[mid] = true
        elseif is_cw_rating then
            cw_custom[#cw_custom + 1] = mid
            cw_set[mid] = true
        end
    end

    CarCatalogCache.total_models         = total_models
    CarCatalogCache.has_superpro_cpu     = has_superpro
    CarCatalogCache.has_clockwork_rating = has_clockwork_rating
    CarCatalogCache.clockwork_custom     = cw_custom
    CarCatalogCache.clockwork_default    = cw_default
    CarCatalogCache.clockwork_set        = cw_set
    CarCatalogCache.ufo_model_id         = ufo_mid
    CarCatalogCache.trolley_model_id     = trolley_mid

    log_info(string.format(
        "Car catalog scan: total=%d, has_superpro_cpu=%s, clockwork_rating(-221)=%d, default_wincars=%d, ufo=%s, trolley=%s",
        total_models, tostring(has_superpro), #cw_custom, #cw_default, tostring(ufo_mid), tostring(trolley_mid)))
    return CarCatalogCache
end

local function is_superpro_class_available()
    return App.opt_allow_custom == true and App.has_superpro_cpu_cars == true
end

local function is_clockwork_class_available()
    return App.has_clockwork_carnage_cars == true
end

local function is_ufo_class_available()
    return App.ufo_model_id ~= nil
end

local function is_trolley_class_available()
    return App.trolley_model_id ~= nil
end

local function get_available_cpu_class_indices()
    local list = { 1, 2, 3, 4, 5, 6, 7, 8 }
    if is_superpro_class_available() then
        list[#list + 1] = 9
    end
    if is_clockwork_class_available() then
        list[#list + 1] = 10
    end
    if is_ufo_class_available() then
        list[#list + 1] = 11
    end
    if is_trolley_class_available() then
        list[#list + 1] = 12
    end
    return list
end

local function compute_target_ratings(cpu_count, class_mode, cup_classes, human_players, allow_custom, has_superpro)
    local targets = {}
    if cpu_count <= 0 then return targets, false end

    local forced_rating = FORCED_CLASS_RATING[class_mode]
    if forced_rating ~= nil then
        local effective_rating = forced_rating
        if forced_rating == 5 and ((not allow_custom) or (not has_superpro)) then
            effective_rating = 4 -- Fallback Super Pro -> Pro
            log_info(string.format("CPU Car Class Super Pro falling back to Pro (allow_custom=%s, has_superpro=%s)",
                tostring(allow_custom), tostring(has_superpro)))
        end
        for i = 1, cpu_count do
            targets[i] = effective_rating
        end
        return targets, true
    end

    if class_mode == "WILDCARD" then
        for i = 1, cpu_count do targets[i] = -1 end
        return targets, false
    end

    if class_mode == "CUP_CLASSES" and cup_classes then
        local total_weight = 0
        for r = 1, 6 do total_weight = total_weight + math.max(0, cup_classes[r] or 0) end
        if total_weight > 0 then
            -- Allocate slots proportionally to cup_classes counts
            local remainders = {}
            local assigned = 0
            for r = 1, 6 do
                local exact = (math.max(0, cup_classes[r] or 0) / total_weight) * cpu_count
                local whole = math.floor(exact)
                for _ = 1, whole do
                    targets[#targets + 1] = r - 1
                    assigned = assigned + 1
                end
                remainders[#remainders + 1] = { rating = r - 1, frac = exact - whole, w = cup_classes[r] or 0 }
            end
            table.sort(remainders, function(a, b)
                if a.frac ~= b.frac then return a.frac > b.frac end
                return a.w > b.w
            end)
            local idx = 1
            while assigned < cpu_count do
                targets[#targets + 1] = remainders[idx].rating
                assigned = assigned + 1
                idx = (idx % #remainders) + 1
            end
            return targets, false
        end
    end

    -- MATCH_PLAYERS (or fallback when cup has no Classes)
    local player_ratings = {}
    for i = 1, #human_players do
        local r = ml.get_car_model_rating(human_players[i].model_id)
        if r ~= nil then player_ratings[#player_ratings + 1] = r end
    end
    if #player_ratings == 0 then player_ratings[1] = 0 end
    for i = 1, cpu_count do
        targets[i] = player_ratings[((i - 1) % #player_ratings) + 1]
    end
    return targets, false
end

function RosterManager.build()
    local total_models = ml.get_total_car_models_count() or 0
    local roster = {}
    local used_models = {}

    -- Human slots 1..player_count
    for i = 1, App.player_count do
        local hp = App.human_players[i] or { player_id = i, name = "Player " .. tostring(i), model_id = 0, skin_id = 0 }
        local mid = hp.model_id or 0
        used_models[mid] = true
        roster[#roster + 1] = {
            slot       = i,
            car_id     = i - 1,
            is_human   = true,
            player_id  = i,
            name       = (hp.name and hp.name ~= "") and hp.name or ("Player " .. tostring(i)),
            model_id   = mid,
            skin_id    = hp.skin_id or 0,
            points     = 0,
            wins       = 0,
            best_place = 99,
            last_place = 99,
        }
    end

    local cpu_count = clamp(App.opt_cpu_count or 0, 0, MAX_TOTAL_CARS - App.player_count)
    if cpu_count > 0 and total_models > 0 then
        local catalog      = ensure_car_catalog_scanned()
        local allow_custom = App.opt_allow_custom == true
        local class_mode   = CPU_CLASS_MODES[App.opt_cpu_class_idx] or "CUP_CLASSES"
        local cup_classes  = App.cup_data and App.cup_data.classes or nil
        local has_superpro = catalog.has_superpro_cpu
        local targets, strict_rating = compute_target_ratings(
            cpu_count, class_mode, cup_classes, App.human_players, allow_custom, has_superpro
        )

        local forced_pool = nil
        local forced_pool_label = nil
        if class_mode == "RATING_CLOCKWORK" then
            forced_pool = {}
            for _, mid in ipairs(catalog.clockwork_default) do
                forced_pool[#forced_pool + 1] = mid
            end
            if allow_custom then
                for _, mid in ipairs(catalog.clockwork_custom) do
                    forced_pool[#forced_pool + 1] = mid
                end
            end
            if #forced_pool == 0 then
                for _, mid in ipairs(catalog.clockwork_custom) do
                    forced_pool[#forced_pool + 1] = mid
                end
            end
            forced_pool_label = "Clockwork Carnage"
            strict_rating = true
        elseif class_mode == "RATING_UFO" and catalog.ufo_model_id ~= nil then
            forced_pool = { catalog.ufo_model_id }
            forced_pool_label = "Ufo"
            strict_rating = true
        elseif class_mode == "RATING_TROLLEY" and catalog.trolley_model_id ~= nil then
            forced_pool = { catalog.trolley_model_id }
            forced_pool_label = "Trolley"
            strict_rating = true
        end

        local function is_allowed(mid)
            if not allow_custom and mid > STOCK_MAX_MODEL_ID then return false end
            return ml.is_car_model_cpu_selectable(mid) == true
        end

        local function collect_pool(rating, allow_dups)
            local pool = {}
            for mid = 0, total_models - 1 do
                if is_allowed(mid) then
                    local ok_rating = (rating == -1) or (ml.get_car_model_rating(mid) == rating)
                    if ok_rating and (allow_dups or not used_models[mid]) then
                        pool[#pool + 1] = mid
                    end
                end
            end
            return pool
        end

        local function pick_cpu_model(target_rating)
            if forced_pool ~= nil then
                -- Forced special pool (Clockwork Carnage / Ufo / Trolley), ignoring CPUSelectable
                local uniq = {}
                for _, mid in ipairs(forced_pool) do
                    if not used_models[mid] then
                        uniq[#uniq + 1] = mid
                    end
                end
                if #uniq > 0 then
                    local mid = uniq[math.random(1, #uniq)]
                    used_models[mid] = true
                    return mid
                end
                if #forced_pool > 0 then
                    return forced_pool[math.random(1, #forced_pool)]
                end
                local fallback_pool = collect_pool(-1, true)
                if #fallback_pool > 0 then return fallback_pool[math.random(1, #fallback_pool)] end
                return 0
            end
            -- 1. Exact rating, unique
            local pool = collect_pool(target_rating, false)
            if #pool > 0 then
                local mid = pool[math.random(1, #pool)]
                used_models[mid] = true
                return mid
            end
            -- 2. Strict forced rating: prefer duplicates of the forced rating over leaking into other ratings
            if strict_rating and target_rating >= 0 then
                pool = collect_pool(target_rating, true)
                if #pool > 0 then return pool[math.random(1, #pool)] end
            end
            -- 3. Nearby ratings, unique (prefer lower rating first, e.g. Super Pro -> Pro)
            if target_rating >= 0 then
                for dist = 1, 5 do
                    for _, sign in ipairs({ -1, 1 }) do
                        local r = target_rating + (dist * sign)
                        if r >= 0 and r <= 5 then
                            pool = collect_pool(r, false)
                            if #pool > 0 then
                                local mid = pool[math.random(1, #pool)]
                                used_models[mid] = true
                                return mid
                            end
                        end
                    end
                end
            end
            -- 4. Allow duplicates in target rating
            pool = collect_pool(target_rating, true)
            if #pool > 0 then return pool[math.random(1, #pool)] end
            -- 5. Any allowed car
            pool = collect_pool(-1, true)
            if #pool > 0 then return pool[math.random(1, #pool)] end
            return 0
        end

        local name_counts = {}
        local chosen_summary = {}
        for i = 1, cpu_count do
            local slot = App.player_count + i
            local mid  = pick_cpu_model(targets[i] or -1)
            local base_name = ml.get_car_name_from_model(mid) or ("CPU " .. tostring(i))
            name_counts[base_name] = (name_counts[base_name] or 0) + 1
            local display_name = base_name
            if name_counts[base_name] > 1 then
                display_name = base_name .. " #" .. tostring(name_counts[base_name])
            end
            local picked_r = ml.get_car_model_rating(mid)
            local r_label = forced_pool_label
                or ((picked_r and RATING_NAMES[picked_r]) or tostring(picked_r))
            chosen_summary[#chosen_summary + 1] = string.format("%s[%s]", display_name, r_label)

            roster[#roster + 1] = {
                slot       = slot,
                car_id     = slot - 1,
                is_human   = false,
                player_id  = 0,
                name       = display_name,
                model_id   = mid,
                skin_id    = 0,
                points     = 0,
                wins       = 0,
                best_place = 99,
                last_place = 99,
            }
        end
        log_info(string.format("Built CPU roster (mode=%s, allow_custom=%s, strict=%s, count=%d): %s",
            class_mode, tostring(allow_custom), tostring(strict_rating), cpu_count, table.concat(chosen_summary, ", ")))
    end

    App.roster = roster
end

function RosterManager.spawn_extended_cars()
    local target_total = math.min(#App.roster, MAX_TOTAL_CARS)
    if target_total <= MAX_NATIVE_CARS then
        return nil
    end

    local native_count = ml.get_car_count() or 0
    if native_count <= 0 then
        return nil
    end

    -- Snapshot RVGL's native starting grid before moving or spawning any cars
    local native_cars = {}
    for cid = 0, native_count - 1 do
        local x, y, z = ml.get_car_pos(cid)
        local yaw, pitch, roll = ml.get_car_angles(cid)
        local rank = (ml.get_car_ranking_position and ml.get_car_ranking_position(cid)) or (cid + 1)
        if x and yaw then
            native_cars[#native_cars + 1] = {
                cid   = cid,
                rank  = rank,
                x = x, y = y, z = z,
                yaw = yaw, pitch = pitch, roll = roll,
            }
        end
    end
    if #native_cars == 0 then
        return nil
    end

    table.sort(native_cars, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.cid < b.cid
    end)

    -- Derive track-aligned backward & lateral vectors (plus elevation slope) from RVGL's real native grid
    local sample_n = math.min(4, #native_cars)
    local front_cx, front_cy, front_cz = 0, 0, 0
    local back_cx, back_cy, back_cz    = 0, 0, 0
    for i = 1, sample_n do
        local fc = native_cars[i]
        local bc = native_cars[#native_cars - sample_n + i]
        front_cx = front_cx + fc.x
        front_cy = front_cy + fc.y
        front_cz = front_cz + fc.z
        back_cx  = back_cx  + bc.x
        back_cy  = back_cy  + bc.y
        back_cz  = back_cz  + bc.z
    end
    front_cx, front_cy, front_cz = front_cx / sample_n, front_cy / sample_n, front_cz / sample_n
    back_cx,  back_cy,  back_cz  = back_cx  / sample_n, back_cy  / sample_n, back_cz  / sample_n

    local ref_yaw   = native_cars[1].yaw   or 0
    local ref_pitch = native_cars[1].pitch or 0
    local ref_roll  = native_cars[1].roll  or 0

    local bx = back_cx - front_cx
    local by = back_cy - front_cy
    local bz = back_cz - front_cz
    local horiz_len = math.sqrt(bx * bx + bz * bz)

    local back_ux, back_uz, slope_y
    if horiz_len > 1.0 then
        back_ux = bx / horiz_len
        back_uz = bz / horiz_len
        slope_y = clamp(by / horiz_len, -0.35, 0.35)
    else
        back_ux = -math.sin(ref_yaw)
        back_uz = -math.cos(ref_yaw)
        slope_y = 0
    end
    local right_ux = -back_uz
    local right_uz = back_ux

    -- Project native cars into local (backward, lateral) frame to find pole line, centerline, and width
    local min_back, max_back = math.huge, -math.huge
    local min_lat,  max_lat  = math.huge, -math.huge
    local proj_list = {}
    for _, c in ipairs(native_cars) do
        local dx = c.x - front_cx
        local dz = c.z - front_cz
        local pb = dx * back_ux  + dz * back_uz
        local pl = dx * right_ux + dz * right_uz
        proj_list[#proj_list + 1] = { pb = pb, pl = pl, y = c.y }
        if pb < min_back then min_back = pb end
        if pb > max_back then max_back = pb end
        if pl < min_lat  then min_lat  = pl end
        if pl > max_lat  then max_lat  = pl end
    end

    local pole_y_sum, pole_y_cnt = 0, 0
    for _, p in ipairs(proj_list) do
        if p.pb <= min_back + 60 then
            pole_y_sum = pole_y_sum + p.y
            pole_y_cnt = pole_y_cnt + 1
        end
    end
    local pole_y = (pole_y_cnt > 0) and (pole_y_sum / pole_y_cnt) or native_cars[1].y

    local center_lat   = (min_lat + max_lat) / 2
    local native_width = max_lat - min_lat
    local native_depth = max_back - min_back

    -- Adaptive column count: 4 columns for 17..24 cars, 5 columns for 25..30 cars
    local cols = (target_total <= 24) and 4 or 5
    local rows = math.ceil(target_total / cols)

    local col_spacing = (cols > 1 and native_width > 10)
        and clamp(native_width / (cols - 1), 125, 175)
        or 150
    local row_spacing = (rows > 1 and native_depth > 10)
        and clamp(native_depth / (rows - 1), 145, 200)
        or 150

    local origin_x = front_cx + back_ux * min_back + right_ux * center_lat
    local origin_z = front_cz + back_uz * min_back + right_uz * center_lat
    local origin_y = pole_y

    -- Build ordered track-aligned grid slots (1 = pole, target_total = back)
    local extended_slots = {}
    for slot_idx = 1, target_total do
        local idx         = slot_idx - 1
        local row         = math.floor(idx / cols)
        local col         = idx % cols
        local cars_in_row = math.min(cols, target_total - row * cols)
        local lat_off     = (col - (cars_in_row - 1) / 2) * col_spacing
        local back_off    = row * row_spacing
        extended_slots[slot_idx] = {
            x     = origin_x + back_ux * back_off + right_ux * lat_off,
            y     = origin_y + slope_y * back_off,
            z     = origin_z + back_uz * back_off + right_uz * lat_off,
            yaw   = ref_yaw,
            pitch = ref_pitch,
            roll  = ref_roll,
        }
    end

    -- Reset car_id mapping for native entries (1..native_count)
    for i = 1, math.min(native_count, target_total) do
        App.roster[i].car_id = i - 1
    end

    -- Dynamically spawn remaining roster cars (native_count+1 .. target_total)
    local spawned = 0
    for i = native_count + 1, target_total do
        local entry = App.roster[i]
        local s = extended_slots[i] or extended_slots[#extended_slots]
        if ml.spawn_car and (ml.get_car_count() or 0) < MAX_TOTAL_CARS then
            local new_cid = ml.spawn_car(entry.model_id, entry.skin_id or 0, s.x, s.y, s.z)
            if new_cid ~= nil then
                entry.car_id = new_cid
                ml.set_car_angles(new_cid, s.yaw, s.pitch, s.roll)
                ml.set_car_controller(new_cid, 5)
                spawned = spawned + 1
            else
                entry.car_id = nil
                log_info(string.format("WARNING: ml.spawn_car returned nil for roster slot %d ('%s', model=%d)",
                    i, tostring(entry.name), tostring(entry.model_id)))
            end
        else
            entry.car_id = nil
            log_info(string.format("WARNING: Cannot spawn roster slot %d ('%s') - car cap or missing API",
                i, tostring(entry.name)))
        end
    end

    log_info(string.format(
        "Extended grid ready: target=%d (native=%d, spawned=%d), layout=%dx%d, spacing=(col=%.0f, row=%.0f), slope_y=%.3f",
        target_total, native_count, spawned, cols, rows, col_spacing, row_spacing, slope_y))
    return extended_slots
end

function RosterManager.enforce_in_race()
    local car_count = ml.get_car_count() or 0
    for i = 1, #App.roster do
        local entry = App.roster[i]
        local cid   = entry.car_id
        if cid ~= nil and cid >= 0 and cid < car_count then
            local cur_model = ml.get_car_model(cid)
            local cur_skin  = ml.get_car_skin(cid)
            local need_refresh = false

            if cur_model ~= entry.model_id then
                ml.set_car_model(cid, entry.model_id)
                need_refresh = true
            end
            if entry.skin_id ~= nil and cur_skin ~= entry.skin_id then
                ml.set_car_skin(cid, entry.skin_id)
                need_refresh = true
            end
            if need_refresh then
                ml.refresh_car(cid)
            end
            if entry.is_human and entry.player_id >= 1 and entry.player_id <= 4 then
                ml.set_player_name(entry.player_id, entry.name)
                if ml.get_car_controller then
                    local ctrl = ml.get_car_controller(cid)
                    if ctrl ~= entry.player_id then
                        log_info(string.format("WARNING: Human slot P%d ('%s') car_id=%d has controller=%s (expected %d)",
                            entry.player_id, entry.name, cid, tostring(ctrl), entry.player_id))
                    end
                end
            end
        end
    end
end

function RosterManager.apply_starting_grid(extended_slots)
    local car_count = ml.get_car_count() or 0
    if car_count < 2 then return end

    if extended_slots and #extended_slots > 0 then
        -- 17..30 cars: arrange onto our track-aligned adaptive grid
        local ordered_entries = {}
        if App.stage_index <= 1 then
            -- Stage 1: CPUs ahead, human players at the back of the full 17..30 grid
            for _, entry in ipairs(App.roster) do
                if not entry.is_human and entry.car_id ~= nil and entry.car_id < car_count then
                    ordered_entries[#ordered_entries + 1] = entry
                end
            end
            for _, entry in ipairs(App.roster) do
                if entry.is_human and entry.car_id ~= nil and entry.car_id < car_count then
                    ordered_entries[#ordered_entries + 1] = entry
                end
            end
        else
            -- Stage 2+: Reverse Championship Standings across all 17..30 slots
            local standings = RosterManager.sort_standings_copy(App.roster)
            for i = #standings, 1, -1 do
                local entry = standings[i]
                if entry.car_id ~= nil and entry.car_id < car_count then
                    ordered_entries[#ordered_entries + 1] = entry
                end
            end
        end

        local n = math.min(#ordered_entries, #extended_slots)
        for slot_idx = 1, n do
            local entry = ordered_entries[slot_idx]
            local slot  = extended_slots[slot_idx]
            ml.set_car_pos(entry.car_id, slot.x, slot.y, slot.z)
            ml.set_car_angles(entry.car_id, slot.yaw, slot.pitch, slot.roll)
        end

        if App.stage_index <= 1 then
            log_info(string.format("Applied Stage 1 Extended Grid (%d cars, humans at back slots %d..%d)",
                n, math.max(1, n - App.player_count + 1), n))
        else
            local leader = ordered_entries[n]
            log_info(string.format("Applied Extended Reverse Championship Grid for Stage %d (%d cars, Leader '%s' -> slot %d)",
                App.stage_index, n, leader and leader.name or "?", n))
        end
        return
    end

    -- Native <= 16 cars: leave Stage 1 untouched; apply Reverse Championship Grid on Stage 2+
    if App.stage_index <= 1 then return end
    local n = math.min(car_count, #App.roster)
    if n < 2 then return end

    -- Snapshot current starting grid slots ordered by initial ranking (1 = pole, N = back)
    local grid_slots = {}
    for cid = 0, n - 1 do
        local x, y, z = ml.get_car_pos(cid)
        local yaw, pitch, roll = ml.get_car_angles(cid)
        local rank = ml.get_car_ranking_position(cid) or (cid + 1)
        if x and yaw then
            grid_slots[#grid_slots + 1] = {
                cid   = cid,
                rank  = rank,
                x = x, y = y, z = z,
                yaw = yaw, pitch = pitch, roll = roll,
            }
        end
    end
    if #grid_slots < n then return end

    table.sort(grid_slots, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.cid < b.cid
    end)

    -- Reverse Championship Standings: lowest points starts pole (slot 1), cup leader starts last (slot N)
    local standings = RosterManager.sort_standings_copy(App.roster)
    local reverse_order = {}
    for i = #standings, 1, -1 do
        reverse_order[#reverse_order + 1] = standings[i]
    end

    for slot_idx = 1, n do
        local entry = reverse_order[slot_idx]
        local slot  = grid_slots[slot_idx]
        if entry and slot and entry.car_id ~= nil then
            ml.set_car_pos(entry.car_id, slot.x, slot.y, slot.z)
            ml.set_car_angles(entry.car_id, slot.yaw, slot.pitch, slot.roll)
        end
    end

    log_info(string.format("Applied Reverse Championship Grid for Stage %d (Leader '%s' -> back of grid)",
        App.stage_index, standings[1] and standings[1].name or "?"))
end

-- ################################################################################################################################ --
-- MODULE 6: PERSISTENCE (PER-PROFILE SAVE & RESUME)
-- ################################################################################################################################ --

local Persistence = {}

local function get_save_rel_under_mods()
    local profile = ml.get_current_profile_name()
    if not profile or profile == "" then profile = "default" end
    return DATA_DIR .. "/save_state_" .. sanitize_filename(profile) .. ".txt"
end

local function esc_field(s)
    return tostring(s or ""):gsub("[|\r\n]", " ")
end

function Persistence.save()
    if #App.stages == 0 or #App.roster == 0 then return false end
    ml.create_dir(DATA_DIR)
    local lines = {
        "version=" .. tostring(SAVE_VERSION),
        "profile=" .. esc_field(ml.get_current_profile_name() or "default"),
        "cup_id=" .. tostring(App.selected_cup_id or 0),
        "cup_folder=" .. esc_field(App.cup_folder),
        "cup_name=" .. esc_field(App.cup_name),
        "stage_index=" .. tostring(App.stage_index),
        "player_count=" .. tostring(App.player_count),
        "difficulty=" .. tostring(App.difficulty),
        "pickups=" .. tostring(App.opt_pickups == true),
        "laps_override=" .. tostring(App.opt_laps_override or 0),
        "point_scheme_name=" .. esc_field(App.point_scheme_name),
        "cpu_class_idx=" .. tostring(App.opt_cpu_class_idx or 1),
        "allow_custom=" .. tostring(App.opt_allow_custom == true),
    }

    local pts_str = {}
    for i = 1, #App.active_points do pts_str[i] = tostring(App.active_points[i]) end
    lines[#lines + 1] = "active_points=" .. table.concat(pts_str, ",")

    for _, st in ipairs(App.stages) do
        lines[#lines + 1] = string.format("stage=%d|%d|%s|%s|%s|%s",
            st.level_id, st.laps,
            tostring(st.mirrored == true), tostring(st.reversed == true),
            esc_field(st.folder), esc_field(st.name))
    end

    for _, r in ipairs(App.roster) do
        lines[#lines + 1] = string.format("roster=%d|%d|%s|%d|%s|%d|%d|%d|%d|%d|%d",
            r.slot, r.car_id or (r.slot - 1), tostring(r.is_human == true), r.player_id,
            esc_field(r.name), r.model_id, r.skin_id or 0,
            r.points, r.wins, r.best_place, r.last_place)
    end

    local ok = ml.write_file(get_save_rel_under_mods(), table.concat(lines, "\n"), false)
    if ok then
        log_info("Saved championship progress (Stage " .. tostring(App.stage_index) .. "/" .. tostring(#App.stages) .. ")")
    end
    return ok
end

function Persistence.clear()
    local rel = get_save_rel_under_mods()
    if ml.file_exists("mods/" .. rel) then
        ml.write_file(rel, "", false)
    end
    App.pending_save = nil
end

function Persistence.load()
    local rel = get_save_rel_under_mods()
    local full = "mods/" .. rel
    if not ml.file_exists(full) then return nil end
    local content = ml.read_file(full)
    if not content or trim(content) == "" then return nil end

    content = content:gsub("\r\n", "\n")
    local kv = {}
    local stages = {}
    local roster = {}

    for line in content:gmatch("[^\n]+") do
        local k, v = line:match("^([^=]+)=(.*)$")
        if k == "stage" then
            local p = split_str(v, "|")
            local lid = tonumber(p[1])
            if lid and lid >= 0 and ml.get_level_name(lid) then
                stages[#stages + 1] = {
                    level_id = lid,
                    laps     = clamp(tonumber(p[2]) or 3, 1, math.max(99, MAX_LAPS_OVERRIDE)),
                    mirrored = (p[3] == "true"),
                    reversed = (p[4] == "true"),
                    folder   = p[5] or (ml.get_level_folder(lid) or ""),
                    name     = p[6] or (ml.get_level_name(lid) or ("Track " .. tostring(lid))),
                }
            end
        elseif k == "roster" then
            local p = split_str(v, "|")
            if #p >= 11 then
                roster[#roster + 1] = {
                    slot       = tonumber(p[1]) or (#roster + 1),
                    car_id     = tonumber(p[2]) or #roster,
                    is_human   = (p[3] == "true"),
                    player_id  = tonumber(p[4]) or 0,
                    name       = p[5] or "Racer",
                    model_id   = tonumber(p[6]) or 0,
                    skin_id    = tonumber(p[7]) or 0,
                    points     = tonumber(p[8]) or 0,
                    wins       = tonumber(p[9]) or 0,
                    best_place = tonumber(p[10]) or 99,
                    last_place = tonumber(p[11]) or 99,
                }
            end
        elseif k then
            kv[k] = v
        end
    end

    local ver = tonumber(kv.version)
    local stage_idx = tonumber(kv.stage_index) or 1
    local pcount = tonumber(kv.player_count) or 0
    if ver ~= SAVE_VERSION or #stages == 0 or #roster == 0 or stage_idx > #stages or pcount < 2 or pcount > 4 then
        return nil
    end

    local pts = parse_int_list(kv.active_points)
    if #pts == 0 then pts = { 10, 6, 4, 3, 2, 1 } end

    return {
        cup_id            = tonumber(kv.cup_id) or 0,
        cup_folder        = kv.cup_folder or "",
        cup_name          = kv.cup_name or "Championship",
        stage_index       = stage_idx,
        player_count      = pcount,
        difficulty        = tonumber(kv.difficulty) or 1,
        pickups           = (kv.pickups ~= "false"),
        laps_override     = tonumber(kv.laps_override) or 0,
        point_scheme_name = kv.point_scheme_name or "",
        active_points     = pts,
        cpu_class_idx     = clamp(tonumber(kv.cpu_class_idx) or 1, 1, #CPU_CLASS_MODES),
        allow_custom      = (kv.allow_custom == "true"),
        stages            = stages,
        roster            = roster,
    }
end

function Persistence.apply_loaded_save(saved)
    App.selected_cup_id   = saved.cup_id
    App.cup_folder        = saved.cup_folder
    App.cup_name          = saved.cup_name
    App.stage_index       = saved.stage_index
    App.player_count      = saved.player_count
    App.difficulty        = saved.difficulty
    App.opt_pickups       = saved.pickups
    App.opt_laps_override = saved.laps_override
    App.point_scheme_name = saved.point_scheme_name
    App.active_points     = saved.active_points
    App.opt_cpu_class_idx = saved.cpu_class_idx
    App.opt_allow_custom  = saved.allow_custom
    App.stages            = saved.stages
    App.roster            = saved.roster
    App.human_players     = {}
    for _, r in ipairs(App.roster) do
        if r.is_human then
            App.human_players[r.player_id] = {
                player_id = r.player_id,
                name      = r.name,
                model_id  = r.model_id,
                skin_id   = r.skin_id,
            }
        end
    end
end

-- ################################################################################################################################ --
-- RACE LAUNCH & SCORING ENGINE
-- ################################################################################################################################ --

local function start_current_stage()
    local stage = App.stages[App.stage_index]
    if not stage then
        App.state = "RETURNING_TO_PODIUM"
        if ml.is_in_race() then
            ml.quit_race()
        end
        return
    end

    SettingsBackup.restore_pause_patch()
    SettingsBackup.set_standings_override(false)
    SettingsBackup.set_track_sfx_muted(false)

    local total_cars  = math.min(#App.roster, MAX_TOTAL_CARS)
    local native_cars = clamp(total_cars, 1, MAX_NATIVE_CARS)
    local cpu_count   = math.max(0, total_cars - App.player_count)
    local laps        = (App.opt_laps_override and App.opt_laps_override > 0) and App.opt_laps_override or stage.laps

    App.race_laps         = laps
    App.race_processed    = false
    App.race_finish_times = {}
    App.race_finish_order = {}
    App.race_finish_ranks = {}
    App.race_finish_src   = {}
    App.race_finish_seq   = 0
    App.race_max_zone     = 1
    App.race_last_zone    = {}
    App.all_cars_finished = false
    App.last_stage_skipped = false
    App.fade_source       = nil
    App.state             = "LOADING_RACE"

    -- Apply persistent RVGL settings (native cap 1..16) so Pause -> Restart preserves identical rules
    ml.set_settings_laps(laps)
    ml.set_settings_cars(native_cars)
    ml.enable_settings_pickups(App.opt_pickups == true)
    ml.enable_settings_multiplayer_cpu(cpu_count > 0)
    ml.set_race_difficulty(App.difficulty)

    local in_race = (ml.is_in_race() == true)
    local model_list = {}
    for i = 1, native_cars do
        local entry = App.roster[i]
        model_list[i] = entry.model_id
        if entry.is_human and entry.player_id >= 1 and entry.player_id <= 4 then
            if not in_race then
                ml.set_frontend_selected_carbox(entry.player_id, entry.model_id)
                ml.set_frontend_selected_skin(entry.player_id, entry.skin_id or 0)
            end
            ml.set_player_name(entry.player_id, entry.name)
        end
    end

    Persistence.save()
    log_info(string.format("Starting Stage %d/%d: %s (level_id=%d, laps=%d, cars=%d, native=%d, pickups=%s)",
        App.stage_index, #App.stages, stage.name, stage.level_id, laps, total_cars, native_cars, tostring(App.opt_pickups)))

    ml.start_race({
        level_id          = stage.level_id,
        game_mode         = 15,
        difficulty        = App.difficulty,
        laps              = laps,
        cars              = native_cars,
        pickups           = (App.opt_pickups == true),
        car_model_id_list = model_list,
    })
end

local function record_car_finish(car_id, source)
    if car_id == nil or App.race_finish_times[car_id] ~= nil then return end
    App.race_finish_seq = App.race_finish_seq + 1
    App.race_finish_order[car_id] = App.race_finish_seq
    App.race_finish_times[car_id] = ml.get_race_time() or 0
    App.race_finish_ranks[car_id] = (ml.get_car_ranking_position and ml.get_car_ranking_position(car_id)) or App.race_finish_seq
    App.race_finish_src[car_id]   = source or "unknown"
end

local function poll_newly_finished_cars()
    if App.race_processed then return end
    local live_car_count = ml.get_car_count() or 0
    local newly = {}
    for _, entry in ipairs(App.roster) do
        local cid = entry.car_id
        if cid ~= nil and cid >= 0 and cid < live_car_count and App.race_finish_times[cid] == nil then
            local lap = ml.get_car_lap(cid) or 0
            if lap > App.race_laps then
                newly[#newly + 1] = {
                    cid  = cid,
                    rank = (ml.get_car_ranking_position and ml.get_car_ranking_position(cid)) or 999,
                }
            end
        end
    end
    if #newly > 0 then
        table.sort(newly, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            return a.cid < b.cid
        end)
        for _, item in ipairs(newly) do
            record_car_finish(item.cid, "poll")
        end
    end
end

local function are_all_roster_cars_finished()
    local live_car_count = ml.get_car_count() or 0
    local checked = 0
    for _, entry in ipairs(App.roster) do
        local cid = entry.car_id
        if cid ~= nil and cid >= 0 and cid < live_car_count then
            checked = checked + 1
            if App.race_finish_times[cid] == nil then
                local lap = ml.get_car_lap(cid) or 0
                if lap <= App.race_laps then
                    return false
                end
            end
        end
    end
    return checked > 0
end

local function compute_standings_rows_and_open_pre_tally(was_skipped)
    if App.race_processed then return end
    if not was_skipped then
        poll_newly_finished_cars()
    end
    App.race_processed     = true
    App.last_stage_skipped = (was_skipped == true)

    -- Snapshot previous championship standings order (before this race's points)
    local prev_sorted = RosterManager.sort_standings_copy(App.roster)
    local prev_rank_by_slot = {}
    for idx, entry in ipairs(prev_sorted) do
        prev_rank_by_slot[entry.slot] = idx
    end

    local race_rank_by_slot = {}
    local time_by_slot      = {}
    local est_by_slot       = {}
    local awarded_by_slot   = {}

    if was_skipped then
        for _, entry in ipairs(App.roster) do
            race_rank_by_slot[entry.slot] = nil
            time_by_slot[entry.slot]      = nil
            est_by_slot[entry.slot]       = false
            awarded_by_slot[entry.slot]   = 0
        end
    else
        local now_race_time  = ml.get_race_time() or 0
        local live_car_count = ml.get_car_count() or #App.roster
        local finished_list   = {}
        local unfinished_list = {}

        for _, entry in ipairs(App.roster) do
            local cid = entry.car_id
            local has_live_car = (cid ~= nil and cid >= 0 and cid < live_car_count)
            local cur_lap   = has_live_car and (ml.get_car_lap(cid) or 0) or 0
            local live_rank = (has_live_car and ml.get_car_ranking_position and ml.get_car_ranking_position(cid)) or 99
            local ftime     = has_live_car and App.race_finish_times[cid] or nil
            local fseq      = has_live_car and App.race_finish_order[cid] or nil
            local frank     = has_live_car and App.race_finish_ranks[cid] or nil

            if ftime ~= nil or cur_lap > App.race_laps then
                finished_list[#finished_list + 1] = {
                    entry       = entry,
                    cid         = cid,
                    seq         = fseq or 9999,
                    cap_time    = ftime or now_race_time,
                    frozen_rank = frank or live_rank,
                    live_rank   = live_rank,
                    lap         = cur_lap,
                    src         = App.race_finish_src[cid] or "lock",
                }
            else
                local completed_laps = math.max(0, cur_lap - 1)
                local vz = has_live_car and ml.get_car_track_zone(cid, true) or 0
                if not vz or vz < 0 then vz = (has_live_car and App.race_last_zone[cid]) or 0 end
                local max_z = math.max(1, App.race_max_zone, vz)
                local frac = (completed_laps + (vz / max_z)) / math.max(1, App.race_laps)
                frac = clamp(frac, 0.05, 0.99)
                local est_time = (now_race_time > 0) and (now_race_time / frac) or 0
                unfinished_list[#unfinished_list + 1] = {
                    entry     = entry,
                    cid       = cid or -1,
                    live_rank = live_rank,
                    progress  = completed_laps + (vz / max_z),
                    lap       = cur_lap,
                    time      = est_time,
                }
            end
        end

        log_info(string.format("Locked race results: finished=%d unfinished=%d race_time=%.2f",
            #finished_list, #unfinished_list, now_race_time))

        -- Sort finished cars strictly by true finish crossing order (never by drifted post-finish live rank!)
        table.sort(finished_list, function(a, b)
            if a.seq ~= b.seq then return a.seq < b.seq end
            if a.cap_time ~= b.cap_time then return a.cap_time < b.cap_time end
            if a.frozen_rank ~= b.frozen_rank then return a.frozen_rank < b.frozen_rank end
            return a.entry.slot < b.entry.slot
        end)

        -- Unfinished cars still have active live ranks; break ties by track progress
        table.sort(unfinished_list, function(a, b)
            if a.live_rank ~= b.live_rank then return a.live_rank < b.live_rank end
            if a.progress ~= b.progress then return a.progress > b.progress end
            return a.entry.slot < b.entry.slot
        end)

        local final_rank = 0
        local last_time  = 0
        for _, item in ipairs(finished_list) do
            final_rank = final_rank + 1
            local slot = item.entry.slot

            -- Look up RVGL official leaderboard time AFTER sorting by true crossing order
            local lb_time = nil
            if final_rank >= 1 and final_rank <= live_car_count and ml.get_leaderboard_time then
                lb_time = ml.get_leaderboard_time(final_rank)
            end
            local used_time = item.cap_time
            if lb_time and lb_time > 0 and (item.cap_time <= 0 or math.abs(lb_time - item.cap_time) <= 2.5) then
                used_time = lb_time
            end

            race_rank_by_slot[slot] = final_rank
            time_by_slot[slot]      = used_time
            est_by_slot[slot]       = false
            awarded_by_slot[slot]   = App.active_points[final_rank] or 0
            if used_time > last_time then last_time = used_time end

            local ctrl = (item.cid ~= nil and item.cid >= 0 and ml.get_car_controller) and ml.get_car_controller(item.cid) or -1
            log_info(string.format("  Finish #%2d: %-18s (cid=%2d ctrl=%d lap=%d src=%-6s seq=%2d cap=%.3f lb=%s used=%.3f frk=%2d lrk=%2d)",
                final_rank, item.entry.name, item.cid, ctrl, item.lap, item.src, item.seq,
                item.cap_time, lb_time and string.format("%.3f", lb_time) or "nil", used_time,
                item.frozen_rank, item.live_rank))
        end

        for _, item in ipairs(unfinished_list) do
            final_rank = final_rank + 1
            local slot = item.entry.slot
            local t = item.time
            if t <= last_time then t = last_time + 0.35 end
            last_time = t
            race_rank_by_slot[slot] = final_rank
            time_by_slot[slot]      = t
            est_by_slot[slot]       = true
            awarded_by_slot[slot]   = App.active_points[final_rank] or 0

            local ctrl = (item.cid ~= nil and item.cid >= 0 and ml.get_car_controller) and ml.get_car_controller(item.cid) or -1
            log_info(string.format("  Finish #%2d: %-18s (cid=%2d ctrl=%d lap=%d UNFINISHED est=%.3f lrk=%2d prog=%.2f)",
                final_rank, item.entry.name, item.cid, ctrl, item.lap, t, item.live_rank, item.progress))
        end
    end

    -- Hide race HUD & suppress RVGL post-race menu cleanly (never strip car controllers mid-finish to avoid RVGL engine crash)
    ml.enable_hud(false)
    SettingsBackup.set_standings_override(true)
    if ml.get_gui() == 1 then
        ml.close_gui()
    end

    -- Build animated standings rows starting in previous standings order
    App.standings_rows          = {}
    App.standings_scroll_row    = 0
    App.standings_scroll_visual = 0
    for idx, entry in ipairs(prev_sorted) do
        local slot = entry.slot
        local rrank = race_rank_by_slot[slot]
        local add_pts = awarded_by_slot[slot] or 0
        App.standings_rows[#App.standings_rows + 1] = {
            entry          = entry,
            prev_rank      = prev_rank_by_slot[slot] or idx,
            cur_rank       = idx,
            race_rank      = rrank,
            finish_time    = time_by_slot[slot],
            is_estimated   = est_by_slot[slot] == true,
            base_points    = entry.points,
            display_points = entry.points,
            pending_points = add_pts,
            awarded_points = add_pts,
            visual_slot    = idx, -- smoothly animated toward cur_rank
        }
    end

    App.input_unlock_time = ml.time_now() + DEBOUNCE_SECONDS

    if was_skipped then
        -- Commit immediately (+0 points to all) and jump directly to POST_RACE_FINAL
        App.stage_index = App.stage_index + 1
        if App.stage_index <= #App.stages then
            Persistence.save()
        else
            Persistence.clear()
        end
        App.state = "POST_RACE_FINAL"
    else
        App.state = "POST_RACE_PRE_TALLY"
    end
end

local function sort_standings_rows_live()
    table.sort(App.standings_rows, function(a, b)
        if a.display_points ~= b.display_points then return a.display_points > b.display_points end
        local aw = a.entry.wins + ((a.race_rank == 1 and a.pending_points == 0) and 1 or 0)
        local bw = b.entry.wins + ((b.race_rank == 1 and b.pending_points == 0) and 1 or 0)
        if aw ~= bw then return aw > bw end
        if a.entry.best_place ~= b.entry.best_place then return a.entry.best_place < b.entry.best_place end
        if a.prev_rank ~= b.prev_rank then return a.prev_rank < b.prev_rank end
        return a.entry.slot < b.entry.slot
    end)
    for idx, row in ipairs(App.standings_rows) do
        row.cur_rank = idx
    end
end

local function finalize_tally()
    for _, row in ipairs(App.standings_rows) do
        row.display_points = row.base_points + row.awarded_points
        row.pending_points = 0
        row.entry.points   = row.display_points
        if row.race_rank then
            row.entry.last_place = row.race_rank
            if row.race_rank < row.entry.best_place then
                row.entry.best_place = row.race_rank
            end
            if row.race_rank == 1 then
                row.entry.wins = row.entry.wins + 1
            end
        end
    end
    sort_standings_rows_live()
    App.stage_index = App.stage_index + 1
    if App.stage_index <= #App.stages then
        Persistence.save()
    else
        Persistence.clear()
    end
    App.state = "POST_RACE_FINAL"
    App.input_unlock_time = ml.time_now() + 0.45
end

-- ################################################################################################################################ --
-- MODULE 7: PODIUM CEREMONY (3D FRONTEND WINCARS + 2D FALLBACK)
-- ################################################################################################################################ --

local Podium = {}

function Podium.begin()
    Persistence.clear()
    -- Restore game settings but keep screensaver off during ceremony
    local prev_ss = SettingsBackup.saved_settings and SettingsBackup.saved_settings.screensaver
    if prev_ss == nil and ml.is_frontend_screensaver_enabled then
        prev_ss = ml.is_frontend_screensaver_enabled()
    end
    SettingsBackup.restore_game_settings(true)
    ml.enable_frontend_screensaver(false)

    App.podium_sorted        = RosterManager.sort_standings_copy(App.roster)
    App.podium_is_3d         = false
    App.podium_cids          = {}
    App.podium_cam           = nil
    App.podium_yaw           = 0
    App.podium_scroll_row    = 0
    App.podium_scroll_visual = 0
    App.state                = "PODIUM_CEREMONY"
    App.input_unlock_time = ml.time_now() + DEBOUNCE_SECONDS

    if ml.get_gui() ~= -1 then
        ml.close_gui()
    end
    ml.play_2d_sound(SFX.FANFARE, 150)

    local folder = ml.get_current_level_folder() or ""
    local car_count = ml.get_car_count() or 0
    log_info(string.format("Entering Podium Ceremony: level='%s', frontend_cars=%d, racers=%d",
        folder, car_count, #App.podium_sorted))

    if string.lower(folder) == "frontend" and car_count >= 3 then
        local wincars = {}
        for cid = 0, 2 do
            local x, y, z = ml.get_car_pos(cid)
            local yaw, pitch, roll = ml.get_car_angles(cid)
            local ox, oy, oz = ml.get_car_body_rendering_offset(cid)
            wincars[#wincars + 1] = {
                car_id   = cid,
                model_id = ml.get_car_model(cid),
                skin_id  = ml.get_car_skin(cid),
                x = x, y = y, z = z,
                yaw = yaw, pitch = pitch, roll = roll,
                ox = ox, oy = oy, oz = oz,
            }
            log_info(string.format("Frontend wincar %d pos=(%.1f, %.1f, %.1f) yaw=%.3f",
                cid, x or 0, y or 0, z or 0, yaw or 0))
        end

        -- Sort wincars by Y ascending (RVGL negative-Y is UP -> smallest Y = highest pedestal = 1st place)
        local sorted_wc = { wincars[1], wincars[2], wincars[3] }
        table.sort(sorted_wc, function(a, b)
            return (a.y or 0) < (b.y or 0)
        end)

        App.podium_cids = { sorted_wc[1].car_id, sorted_wc[2].car_id, sorted_wc[3].car_id }

        for place = 1, 3 do
            local cid = App.podium_cids[place]
            local racer = App.podium_sorted[place]
            if racer then
                ml.set_car_model(cid, racer.model_id)
                ml.set_car_skin(cid, racer.skin_id or 0)
                ml.refresh_car(cid)
                ml.set_car_body_rendering_offset(cid, 0, 0, 0)
            else
                -- < 3 total racers (e.g. 2-player, 0-CPU): hide unused 3rd pedestal wincar
                ml.set_car_body_rendering_offset(cid, 0, 9999999, 0)
            end
        end

        -- Frame camera facing the 3-car podium centroid (upper half of screen)
        local cx = ((wincars[1].x or 0) + (wincars[2].x or 0) + (wincars[3].x or 0)) / 3
        local cy = ((wincars[1].y or 0) + (wincars[2].y or 0) + (wincars[3].y or 0)) / 3
        local cz = ((wincars[1].z or 0) + (wincars[2].z or 0) + (wincars[3].z or 0)) / 3

        -- Use wincar 1's initial forward yaw to position camera cleanly in front of the podium
        local ref_yaw = sorted_wc[1].yaw or 0
        local dist    = 460
        local cam_x   = cx + math.sin(ref_yaw) * dist
        local cam_z   = cz + math.cos(ref_yaw) * dist
        local cam_y   = cy - 110 -- slightly above podium (negative Y is up)

        -- Look toward podium centroid (offset slightly downward in view so cars sit in upper half)
        local dx = cx - cam_x
        local dy = (cy + 55) - cam_y
        local dz = cz - cam_z
        local horiz = math.sqrt(dx * dx + dz * dz)
        local look_yaw   = safe_atan2(dx, dz)
        local look_pitch = safe_atan2(dy, math.max(1, horiz))

        App.podium_cam = { x = cam_x, y = cam_y, z = cam_z, yaw = look_yaw, pitch = look_pitch, roll = 0 }
        App.podium_yaw = ref_yaw
        App.podium_is_3d = true

        -- Optional trophy spawned cleanly above 1st-place car
        local trophy_id = ml.spawn_object(48, sorted_wc[1].x or cx, (sorted_wc[1].y or cy) - 95, sorted_wc[1].z or cz, ref_yaw, 0, 0)

        SettingsBackup.podium_backup = {
            wincars          = wincars,
            trophy_obj_id    = trophy_id,
            prev_screensaver = prev_ss,
        }
    else
        SettingsBackup.podium_backup = {
            prev_screensaver = prev_ss,
        }
    end
end

function Podium.update(dt)
    if ml.get_gui() == 0 then
        ml.close_gui()
    end
    if not App.podium_is_3d then return end

    App.podium_yaw = App.podium_yaw + (0.75 * dt)
    if App.podium_yaw > math.pi then App.podium_yaw = App.podium_yaw - (math.pi * 2) end

    for place = 1, 3 do
        local cid = App.podium_cids[place]
        if cid ~= nil and App.podium_sorted[place] then
            ml.set_car_angles(cid, App.podium_yaw, 0, 0)
        end
    end

    if App.podium_cam then
        local c = App.podium_cam
        ml.set_camera_pos(c.x, c.y, c.z)
        ml.set_camera_angles(c.yaw, c.pitch, c.roll)
    end
end

function Podium.exit_to_main_menu()
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
    SettingsBackup.restore_podium_scene()
    SettingsBackup.restore_game_settings(false)
    App.state = "IDLE"
    App.podium_is_3d = false
    App.podium_sorted = {}
    ml.open_gui(0)
end

-- ################################################################################################################################ --
-- MODULE 8: MENU FLOW (GUI 20 -> 17 -> 3 -> 4 -> 5/24 -> PRE-START, PLUS PAUSE MENU GUI 1)
-- ################################################################################################################################ --

local MenuFlow = {}

local function find_gui2_championship_button()
    if App.gui20_champ_btn_id ~= nil then return App.gui20_champ_btn_id end
    local keywords = { "championship", "mistrzostw", "campionato", "meisterschaft", "campeonato", "championnat", "kampioenschap", "mistrovstv", "bajnoks" }
    local matched = nil
    for idx = 0, 7 do
        local sid = get_gui_button_str_id(2, idx)
        if sid then
            local txt = ml.read_string(sid) or ""
            if not App.gui2_logged then
                log_info(string.format("GUI 2 btn[%d]: string_id=%d text='%s'", idx, sid, txt))
            end
            if sid == 20 then
                matched = idx
            elseif matched == nil then
                local lower = string.lower(txt)
                for _, kw in ipairs(keywords) do
                    if lower:find(kw, 1, true) then
                        matched = idx
                        break
                    end
                end
            end
        end
    end
    App.gui2_logged = true
    App.gui20_champ_btn_id = matched or 1 -- Default RVGL Start Race Menu index 1 = Championship (string_id 20)
    log_info("Using GUI 2 button index " .. tostring(App.gui20_champ_btn_id) .. " for Championship injection")
    return App.gui20_champ_btn_id
end

local function find_gui1_next_track_button()
    local btn_count = ml.get_current_gui_buttons_count() or 0
    local keywords = { "next track", "select track", "change track", "nastepny tor", "następny tor", "wybierz tor", "pista", "strecke", "circuit", "trasa" }
    local matched_idx = nil
    local matched_sid = nil
    for idx = 0, btn_count - 1 do
        local sid = ml.get_current_gui_button_string_id(idx)
        if sid then
            local txt = ml.read_string(sid) or ""
            if not App.gui1_logged then
                log_info(string.format("GUI 1 btn[%d]: string_id=%d text='%s'", idx, sid, txt))
            end
            if sid == 124 then
                matched_idx = idx
                matched_sid = sid
            elseif matched_idx == nil then
                local lower = string.lower(txt)
                for _, kw in ipairs(keywords) do
                    if lower:find(kw, 1, true) then
                        matched_idx = idx
                        matched_sid = sid
                        break
                    end
                end
            end
        end
    end
    App.gui1_logged = true
    if matched_idx ~= nil then return matched_idx, matched_sid end
    -- Fallback to index 2 (standard slot between Restart and Options in RVGL Single Race Pause)
    if btn_count >= 4 then
        local sid = ml.get_current_gui_button_string_id(2)
        if sid then return 2, sid end
    end
    return -1, nil
end

local function schedule_menu_transition(delay_ms, fn)
    App.state = "TRANSITIONING"
    App.menu_stack_dirty = true
    ml.set_timeout(delay_ms or 60, function()
        if App.state == "TRANSITIONING" then
            fn()
        end
    end)
end

function MenuFlow.enter_cup_selection()
    SettingsBackup.capture_game_settings()
    ml.enable_random_cars(false)
    ml.enable_random_tracks(false)
    SettingsBackup.apply_temp_cup_unlocks()
    schedule_menu_transition(60, function()
        App.state = "SELECT_CUP"
        ml.set_game_mode(7)
        ml.open_gui(17)
        if App.selected_cup_id and App.selected_cup_id >= 0 then
            ml.set_frontend_selected_championship(App.selected_cup_id)
        end
        log_info("Entered SELECT_CUP (GUI 17)")
    end)
end

function MenuFlow.open_prestart_from_gui6()
    -- Capture finalized split-screen players before dismissing GUI 6
    App.human_players = {}
    for p = 1, App.player_count do
        local mid  = ml.get_frontend_selected_carbox(p)
        local skin = ml.get_frontend_selected_skin(p) or 0
        local name = ml.get_player_name(p)
        if not name or trim(name) == "" then name = "Player " .. tostring(p) end
        App.human_players[p] = {
            player_id = p,
            name      = name,
            model_id  = mid or 0,
            skin_id   = skin,
        }
    end
    App.difficulty = ml.get_race_difficulty() or 1

    -- Pre-fill Pre-Start Settings with Cup defaults
    local cup = App.cup_data
    local default_total = clamp(cup and cup.num_cars or 8, App.player_count, MAX_TOTAL_CARS)
    App.opt_cpu_count     = math.max(0, default_total - App.player_count)
    App.opt_laps_override = 0
    App.opt_pickups       = (cup and cup.pickups ~= false)
    local catalog = ensure_car_catalog_scanned()
    App.opt_cpu_class_idx          = 1
    App.opt_allow_custom           = (ml.is_championship_custom_cars_enabled and ml.is_championship_custom_cars_enabled() == true) or false
    App.has_superpro_cpu_cars      = catalog.has_superpro_cpu
    App.has_clockwork_carnage_cars = catalog.has_clockwork_rating
    App.ufo_model_id               = catalog.ufo_model_id
    App.trolley_model_id           = catalog.trolley_model_id
    App.point_schemes     = PointSchemes.build_list(cup and cup.points or nil)
    App.opt_scheme_idx    = 1
    App.prestart_cursor   = 1

    ml.close_gui()
    App.state = "PRE_START_SETTINGS"
    App.input_unlock_time = ml.time_now() + 0.25
end

function MenuFlow.update_frontend()
    local gui = ml.get_gui()

    if gui == 0 and App.state == "IDLE" then
        App.menu_stack_dirty = false
    end

    -- 1. Inject native Championship button onto GUI 20 (Multi-Player Mode Menu)
    if gui == 20 then
        if not App.gui20_injected then
            local champ_btn = find_gui2_championship_button()
            App.gui20_response_id = ml.get_current_gui_buttons_count() or 2
            ml.add_gui_button_to_current_gui(2, champ_btn)
            if ml.refresh_current_gui_size then
                ml.refresh_current_gui_size()
            end
            App.gui20_injected = true
            if App.gui20_remember then
                ml.set_current_gui_selected_response(App.gui20_response_id)
            end
        end
        App.gui20_remember = (ml.get_current_gui_selected_response() == App.gui20_response_id)
    elseif App.gui20_injected then
        App.gui20_injected  = false
        App.gui20_response_id = -1
    end

    if App.state == "TRANSITIONING" then return end

    -- 2. Guard against RVGL briefly entering GUI 7 after confirming a cup on GUI 17
    if App.state == "SELECT_CUP" and gui == 7 then
        local cid = ml.get_frontend_selected_championship()
        local parsed = cid and CupParser.parse(cid) or nil
        if parsed and parsed.valid then
            App.selected_cup_id = cid
            App.cup_data        = parsed
            SettingsBackup.restore_cup_unlocks()
            schedule_menu_transition(60, function()
                App.state = "SELECT_DIFFICULTY"
                ml.set_game_mode(15)
                ml.open_gui(3)
                log_info("Entered SELECT_DIFFICULTY (GUI 3) from GUI 7 guard")
            end)
        else
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            if parsed and #parsed.missing_tracks > 0 then
                ml.announce(Locale.t("cup_missing_tracks", table.concat(parsed.missing_tracks, ", ")), 3.5)
            end
            schedule_menu_transition(60, function()
                App.state = "SELECT_CUP"
                ml.open_gui(17)
            end)
        end
        return
    end

    -- 3. Track progression from Difficulty -> Names -> Cars -> Intercept GUI 6
    if App.state == "SELECT_DIFFICULTY" and gui == 4 then
        App.state = "SELECT_NAMES"
    elseif (App.state == "SELECT_NAMES" or App.state == "SELECT_DIFFICULTY") and (gui == 5 or gui == 24) then
        App.state = "SELECT_CARS"
        SettingsBackup.set_track_sfx_muted(true)
    elseif App.state == "SELECT_CARS" and gui == 6 then
        MenuFlow.open_prestart_from_gui6()
        return
    elseif App.state == "SELECT_CARS" and gui == 4 then
        App.state = "SELECT_NAMES"
        SettingsBackup.set_track_sfx_muted(false)
    elseif App.state == "SELECT_NAMES" and gui == 3 then
        App.state = "SELECT_DIFFICULTY"
    elseif (App.state == "SELECT_DIFFICULTY" or App.state == "SELECT_NAMES" or App.state == "SELECT_CARS") and (gui == 0 or gui == 2 or gui == 18 or gui == 19 or gui == 20) then
        -- User backed all the way out to main/multiplayer menus
        SettingsBackup.restore_cup_unlocks()
        SettingsBackup.set_track_sfx_muted(false)
        SettingsBackup.restore_game_settings(false)
        App.state = "IDLE"
    end
end

function MenuFlow.update_pause_menu()
    if App.state ~= "RACING" or not ml.is_in_race() then
        if App.active_yesno_mode ~= "SKIP_TRACK" then
            SettingsBackup.restore_pause_patch()
        end
        return
    end

    local gui = ml.get_gui()
    if gui == 1 then
        if not SettingsBackup.pause_str_backup then
            local idx, sid = find_gui1_next_track_button()
            App.pause_skip_btn_idx = idx
            if idx >= 0 and sid then
                local orig = ml.read_string(sid) or "Next Track"
                SettingsBackup.pause_str_backup = { string_id = sid, original_text = orig }
                ml.replace_string(sid, Locale.t("skip_track_native"), 1)
                if ml.refresh_current_gui_size then
                    ml.refresh_current_gui_size()
                end
            end
        end

        -- Targeted override ONLY while Skip Track is highlighted
        local sel = ml.get_current_gui_selected_response()
        if App.pause_skip_btn_idx >= 0 and sel == App.pause_skip_btn_idx then
            if not SettingsBackup.pause_override then
                ml.start_gui_override()
                SettingsBackup.pause_override = true
            end
        else
            if SettingsBackup.pause_override then
                ml.stop_gui_override()
                SettingsBackup.pause_override = false
            end
        end
    elseif gui ~= 21 or App.active_yesno_mode ~= "SKIP_TRACK" then
        SettingsBackup.restore_pause_patch()
    end
end

function MenuFlow.on_gui_response(gui_id, response)
    -- 1. Handle our own isolated GUI 21 prompts
    if gui_id == 21 and App.active_yesno_mode ~= nil then
        local mode = App.active_yesno_mode
        App.active_yesno_mode = nil

        if mode == "RESUME_SAVE" then
            ml.stop_gui_override()
            ml.close_gui()
            if response == 0 and App.pending_save then
                -- Resume selected
                local saved = App.pending_save
                if App.player_count ~= saved.player_count then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    ml.set_gui_info_box_time(4.5)
                    ml.set_gui_info_box_text({
                        Locale.t("mismatch_line1", saved.player_count),
                        Locale.t("mismatch_line2", App.player_count),
                        Locale.t("mismatch_line3", saved.player_count),
                    })
                    ml.open_gui(23)
                    App.state = "IDLE"
                else
                    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
                    SettingsBackup.capture_game_settings()
                    Persistence.apply_loaded_save(saved)
                    App.pending_save = nil
                    App.fade_timer   = 0
                    App.fade_source  = "resume"
                    App.state        = "STAGE_TRANSITION_FADE"
                end
            elseif response == 1 then
                -- New Cup selected
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
                Persistence.clear()
                MenuFlow.enter_cup_selection()
            else
                -- Esc pressed: return to GUI 20
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                App.state = "IDLE"
                ml.open_gui(20)
            end
            return
        elseif mode == "SKIP_TRACK" then
            SettingsBackup.restore_pause_patch()
            ml.stop_gui_override()
            ml.close_gui()
            if response == 0 then
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
                compute_standings_rows_and_open_pre_tally(true)
            else
                -- No or Esc -> reopen Pause Menu so race remains paused
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                ml.open_gui(1)
            end
            return
        end
    end

    -- 2. GUI 20: Championship button selected
    if gui_id == 20 and App.gui20_response_id >= 0 and response == App.gui20_response_id then
        if not ensure_gui_utility() then
            ml.announce(Locale.t("missing_util"), 4.0)
            return
        end
        App.player_count = clamp(ml.get_racing_player_count() or 2, 2, 4)
        local saved = Persistence.load()
        if saved then
            App.pending_save      = saved
            App.state             = "RESUME_PROMPT"
            App.active_yesno_mode = "RESUME_SAVE"
            ml.start_gui_override()
            ml.set_gui_yes_or_no_text(0, Locale.t("resume_caption", saved.cup_name, saved.stage_index, #saved.stages))
            ml.set_gui_yes_or_no_text(1, Locale.t("resume_yes"))
            ml.set_gui_yes_or_no_text(2, Locale.t("resume_no"))
            ml.open_gui(21)
        else
            MenuFlow.enter_cup_selection()
        end
        return
    end

    -- 3. GUI 17: Championship Selection
    if gui_id == 17 and App.state == "SELECT_CUP" then
        local search = ml.get_championship_search and ml.get_championship_search() or ""
        if search ~= "" then return end

        if response == -1 then
            schedule_menu_transition(60, function()
                SettingsBackup.restore_cup_unlocks()
                SettingsBackup.restore_game_settings(false)
                App.state = "IDLE"
                App.gui20_remember = true
                ml.set_game_mode(15)
                ml.open_gui(20)
                log_info("Returned from GUI 17 to GUI 20")
            end)
            return
        elseif response == 0 then
            local cid = ml.get_frontend_selected_championship()
            local parsed = cid and CupParser.parse(cid) or nil
            if not parsed or not parsed.valid then
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                local miss = (parsed and #parsed.missing_tracks > 0) and table.concat(parsed.missing_tracks, ", ") or "?"
                ml.announce(Locale.t("cup_missing_tracks", miss), 3.5)
                schedule_menu_transition(60, function()
                    App.state = "SELECT_CUP"
                    ml.open_gui(17)
                end)
                return
            end
            App.selected_cup_id = cid
            App.cup_data        = parsed
            SettingsBackup.restore_cup_unlocks()
            schedule_menu_transition(60, function()
                App.state = "SELECT_DIFFICULTY"
                ml.set_game_mode(15)
                ml.open_gui(3)
                log_info("Confirmed cup '" .. parsed.name .. "' -> GUI 3")
            end)
            return
        end
    end

    -- 4. GUI 3: Difficulty -> deferred Esc back to GUI 17 (runs after RVGL's native cancel)
    if gui_id == 3 and App.state == "SELECT_DIFFICULTY" then
        if response == -1 then
            schedule_menu_transition(60, function()
                SettingsBackup.apply_temp_cup_unlocks()
                App.state = "SELECT_CUP"
                ml.set_game_mode(7)
                ml.open_gui(17)
                ml.set_frontend_selected_championship(App.selected_cup_id)
                log_info("Returned from GUI 3 to GUI 17")
            end)
            return
        end
    end

    -- 5. GUI 4: Player Name Entry -> guard Esc so RVGL's corrupted PrevMenu never jumps to GUI 20
    if gui_id == 4 and App.state == "SELECT_NAMES" and response == -1 then
        schedule_menu_transition(60, function()
            local cur = ml.get_gui()
            if cur == 5 or cur == 24 then
                -- Native P2/P3/P4 backing up to previous player's Car Selection
                App.state = "SELECT_CARS"
                SettingsBackup.set_track_sfx_muted(true)
            elseif cur == 3 then
                App.state = "SELECT_DIFFICULTY"
                SettingsBackup.set_track_sfx_muted(false)
            else
                -- RVGL jumped to GUI 20 / stalled on GUI 4 due to PrevMenu corruption -> force GUI 3
                SettingsBackup.set_track_sfx_muted(false)
                ml.set_game_mode(15)
                App.state = "SELECT_DIFFICULTY"
                ml.open_gui(3)
                log_info("Recovered GUI 4 Esc (was gui=" .. tostring(cur) .. ") -> GUI 3")
            end
        end)
        return
    end

    -- 5b. GUI 5: Car Selection -> guard Esc against corrupted PrevMenu (ignoring car search Esc)
    if gui_id == 5 and App.state == "SELECT_CARS" and response == -1 then
        local csearch = ml.get_car_search and ml.get_car_search() or ""
        if csearch ~= "" then return end
        schedule_menu_transition(60, function()
            local cur = ml.get_gui()
            if cur == 4 then
                App.state = "SELECT_NAMES"
                SettingsBackup.set_track_sfx_muted(false)
            elseif cur == 5 or cur == 24 then
                -- Still inside car selection (e.g. search cleared)
                App.state = "SELECT_CARS"
            else
                SettingsBackup.set_track_sfx_muted(false)
                ml.set_game_mode(15)
                App.state = "SELECT_NAMES"
                ml.open_gui(4)
                log_info("Recovered GUI 5 Esc (was gui=" .. tostring(cur) .. ") -> GUI 4")
            end
        end)
        return
    end

    -- 5c. Repair corrupted RVGL PrevMenu chain (GUI 20 -> 19 -> 18 -> 2 -> 0) after returning to IDLE
    if App.state == "IDLE" and App.menu_stack_dirty and response == -1 then
        local back_map = { [20] = 19, [19] = 18, [18] = 2, [2] = 0 }
        local target_gui = back_map[gui_id]
        if target_gui ~= nil then
            ml.set_timeout(60, function()
                if App.state == "IDLE" and ml.get_gui() ~= target_gui then
                    ml.open_gui(target_gui)
                    log_info(string.format("Repaired PrevMenu back-step: GUI %d -> GUI %d", gui_id, target_gui))
                end
                if target_gui == 0 then
                    App.menu_stack_dirty = false
                end
            end)
            return
        end
    end

    -- 6. GUI 1: Pause Menu Skip Track response
    if gui_id == 1 and App.state == "RACING" and SettingsBackup.pause_override then
        if response == App.pause_skip_btn_idx then
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            App.active_yesno_mode = "SKIP_TRACK"
            ml.set_gui_yes_or_no_text(0, Locale.t("skip_caption"))
            ml.set_gui_yes_or_no_text(1, Locale.t("yes"))
            ml.set_gui_yes_or_no_text(2, Locale.t("no"))
            ml.open_gui(21)
            return
        elseif response == -1 then
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            SettingsBackup.restore_pause_patch()
            ml.close_gui()
            return
        end
    end
end

-- ################################################################################################################################ --
-- MODULE 9: UI RENDERER (100% CustomGuiUtility)
-- ################################################################################################################################ --

local UI = {}

local function draw_centered_sprite_text(cx, y, text, r, g, b, a, scale)
    local safe = sprite_safe(text)
    local tw = measure_ui_text(safe, scale) or 0
    draw_ui_text(cx - tw / 2, y, safe, r, g, b, a or 255, scale)
end

function UI.draw_prestart_settings()
    if not ensure_gui_utility() then return end
    local sw, sh = ml.get_screen_size()
    local tr, tg, tb = get_theme_rgb()

    local margin_x = math.max(50, (sw - 1480) / 2)
    local total_w  = math.min(1480, sw - margin_x * 2)
    local top_y    = 70
    local total_h  = sh - 140
    local gap      = 28
    local left_w   = math.floor(total_w * 0.47)
    local right_w  = total_w - left_w - gap
    local left_x   = margin_x
    local right_x  = left_x + left_w + gap

    -- Subtle dark backdrop behind both frames
    ml.draw_rect(left_x - 8,  top_y - 8, left_w + 16,  total_h - 62, 16, 18, 28, 195)
    ml.draw_rect(right_x - 8, top_y - 8, right_w + 16, total_h - 62, 16, 18, 28, 195)

    draw_frame(left_x,  top_y, left_w,  total_h - 78, tr, tg, tb, 255, 1.0)
    draw_frame(right_x, top_y, right_w, total_h - 78, tr, tg, tb, 255, 1.0)

    -- LEFT PANEL: CUP SUMMARY
    local cup = App.cup_data or { name = "Cup", stages = {}, has_special_dir = false }
    local lx = left_x + 30
    local ly = top_y + 26
    draw_ui_text(lx, ly, Locale.ts("cup_summary"), 255, 215, 70, 255, 0.88)
    ly = ly + 42
    draw_ui_text(lx, ly, sprite_safe(cup.name), 255, 255, 255, 255, 0.95)
    ly = ly + 46

    draw_ui_text(lx, ly, Locale.ts("stages_header", #cup.stages), 150, 200, 255, 255, 0.72)
    ly = ly + 34

    local max_visible_stages = math.min(#cup.stages, 10)
    local stage_row_h = (#cup.stages > 7) and 32 or 38
    for i = 1, max_visible_stages do
        local st = cup.stages[i]
        local eff_laps = (App.opt_laps_override > 0) and App.opt_laps_override or st.laps
        local line = string.format("%d. %s  (%s)", i, st.name, Locale.t("laps_short", eff_laps))
        if st.mirrored or st.reversed then
            line = line .. " {FFBB55}" .. Locale.t("badge_normal_dir") .. "{FFFFFF}"
        end
        draw_ui_text(lx + 10, ly, sprite_safe(line), 235, 235, 235, 255, 0.65)
        ly = ly + stage_row_h
    end
    if #cup.stages > max_visible_stages then
        draw_ui_text(lx + 10, ly, string.format("... +%d more", #cup.stages - max_visible_stages), 180, 180, 180, 255, 0.62)
        ly = ly + 28
    end

    if cup.has_special_dir then
        ly = ly + 6
        draw_ui_text(lx, ly, Locale.ts("note_normal_dir"), 255, 195, 80, 255, 0.56)
    end

    -- Players summary near bottom of left panel
    local py_hdr = top_y + total_h - 320
    draw_ui_text(lx, py_hdr, Locale.ts("players_header"), 150, 200, 255, 255, 0.72)
    local card_y = py_hdr + 34
    for p = 1, App.player_count do
        local hp = App.human_players[p]
        if hp then
            local row_y = card_y + (p - 1) * 52
            draw_carbox_by_model(hp.model_id, lx + 4, row_y, 44, 44, 255, 255, 255, 255)
            local pcol = PLAYER_COLORS[p] or "{FFFFFF}"
            local cname = ml.get_car_name_from_model(hp.model_id) or "Car"
            local txt = string.format("%sP%d: %s{FFFFFF} - %s", pcol, p, hp.name, cname)
            draw_ui_text(lx + 58, row_y + 10, sprite_safe(txt), 255, 255, 255, 255, 0.68)
        end
    end

    -- RIGHT PANEL: OVERRIDE SETTINGS
    local rx = right_x + 32
    local ry = top_y + 26
    draw_ui_text(rx, ry, Locale.ts("settings_header"), 255, 215, 70, 255, 0.88)

    local cup_def_cpus = math.max(0, clamp(cup.num_cars or 8, App.player_count, MAX_TOTAL_CARS) - App.player_count)
    local total_selected_cars = App.player_count + App.opt_cpu_count
    local cpu_val = tostring(App.opt_cpu_count)
    if App.opt_cpu_count == cup_def_cpus then
        cpu_val = cpu_val .. " (" .. Locale.t("val_cup_default") .. ")"
    elseif total_selected_cars > MAX_NATIVE_CARS then
        cpu_val = Locale.t("cars_total_fmt", App.opt_cpu_count, total_selected_cars)
    end

    local laps_val = (App.opt_laps_override == 0)
        and Locale.t("val_per_stage")
        or tostring(App.opt_laps_override)

    local scheme = App.point_schemes[App.opt_scheme_idx] or App.point_schemes[1]
    local scheme_val = scheme and scheme.name or Locale.t("scheme_cup")

    local pickups_val = App.opt_pickups and Locale.t("val_on") or Locale.t("val_off")

    if App.opt_cpu_class_idx == 9 and not is_superpro_class_available() then
        App.opt_cpu_class_idx = 8
    elseif (App.opt_cpu_class_idx == 10 and not is_clockwork_class_available())
        or (App.opt_cpu_class_idx == 11 and not is_ufo_class_available())
        or (App.opt_cpu_class_idx == 12 and not is_trolley_class_available()) then
        App.opt_cpu_class_idx = 1
    end

    local cls_labels = {
        Locale.t("cls_cup"),
        Locale.t("cls_players"),
        Locale.t("cls_wildcard"),
        Locale.t("cls_rookie"),
        Locale.t("cls_amateur"),
        Locale.t("cls_advanced"),
        Locale.t("cls_semipro"),
        Locale.t("cls_pro"),
        Locale.t("cls_superpro"),
        Locale.t("cls_clockwork"),
        Locale.t("cls_ufo"),
        Locale.t("cls_trolley"),
    }
    local cls_val = cls_labels[App.opt_cpu_class_idx] or cls_labels[1]

    local pool_val = App.opt_allow_custom and Locale.t("pool_custom") or Locale.t("pool_stock")

    local items = {
        { label = Locale.t("opt_cpus"),      value = "< " .. cpu_val .. " >" },
        { label = Locale.t("opt_laps"),      value = "< " .. laps_val .. " >" },
        { label = Locale.t("opt_points"),    value = "< " .. scheme_val .. " >" },
        { label = Locale.t("opt_pickups"),   value = "< " .. pickups_val .. " >" },
        { label = Locale.t("opt_cpu_class"), value = "< " .. cls_val .. " >" },
        { label = Locale.t("opt_cpu_pool"),  value = "< " .. pool_val .. " >" },
    }

    local row_y = ry + 60
    for idx, item in ipairs(items) do
        local selected = (App.prestart_cursor == idx)
        if selected then
            draw_panel(right_x + 20, row_y - 8, right_w - 40, 62, 230, 194, 0, 210, 0.8)
        else
            ml.draw_rect(right_x + 24, row_y - 4, right_w - 48, 54, 28, 34, 52, 140)
        end
        local lr, lg, lb = selected and 255 or 190, selected and 255 or 210, selected and 255 or 235
        draw_ui_text(rx + 6, row_y + 10, sprite_safe(item.label), lr, lg, lb, 255, 0.72)

        local val_safe = sprite_safe(item.value)
        local vw = measure_ui_text(val_safe, 0.72) or 0
        draw_ui_text(right_x + right_w - 38 - vw, row_y + 10, val_safe, 255, 240, 140, 255, 0.72)
        row_y = row_y + 78
    end

    -- Active points preview strip
    local pts_preview = "Points: " .. format_points_preview(scheme and scheme.points or nil)
    draw_ui_text(rx + 6, row_y + 4, sprite_safe(pts_preview), 170, 215, 255, 255, 0.62)

    -- START CHAMPIONSHIP BUTTON (item 7)
    local start_selected = (App.prestart_cursor == 7)
    local btn_y = top_y + total_h - 175
    local btn_w = right_w - 80
    local btn_x = right_x + 40
    if start_selected then
        draw_panel(btn_x, btn_y, btn_w, 68, 230, 194, 0, 255, 1.0)
    else
        draw_panel(btn_x, btn_y, btn_w, 68, tr, tg, tb, 220, 0.9)
    end
    draw_centered_sprite_text(btn_x + btn_w / 2, btn_y + 20, Locale.t("opt_start"), 255, 255, 255, 255, 0.85)

    -- Footer hint bar
    local foot_y = top_y + total_h - 56
    ml.draw_rect(left_x - 8, foot_y - 6, total_w + 16, 52, 14, 16, 26, 200)
    draw_frame(left_x, foot_y, total_w, 40, tr, tg, tb, 230, 0.7)
    draw_centered_sprite_text(sw / 2, foot_y + 9, Locale.t("prestart_hint"), 200, 220, 255, 255, 0.60)
end

function UI.draw_waiting_for_confirm_prompt()
    if not ensure_gui_utility() then return end
    local sw, sh = ml.get_screen_size()
    local tr, tg, tb = get_theme_rgb()
    local key = App.all_cars_finished and "wait_all_prompt" or "wait_cpus_prompt"
    local text = Locale.ts(key)
    local tw, th = measure_ui_text(text, 0.72)
    tw = (tw and tw > 0) and tw or 600
    th = (th and th > 0) and th or 24
    local tx = (sw - tw) / 2
    local ty = sh - 86
    if check_game_sprite_font() and draw_frame_text_box then
        draw_frame_text_box(text, tx, ty, 26, 14, tr, tg, tb, 255, 0.72)
    else
        local pad_x, pad_y = 26, 14
        ml.draw_rect(tx - pad_x, ty - pad_y, tw + pad_x * 2, th + pad_y * 2, 16, 18, 28, 200)
        draw_frame(tx - (pad_x - 6), ty - (pad_y - 4), tw + (pad_x - 6) * 2, th + (pad_y - 4) * 2, tr, tg, tb, 255, 0.8)
        draw_ui_text(tx, ty, text, 255, 230, 120, 255, 0.72)
    end
end

local function get_standings_layout(sh)
    local n = #App.standings_rows
    local row_h, box_sz, font_sc
    if n <= 8 then
        row_h, box_sz, font_sc = 62, 48, 0.76
    elseif n <= 12 then
        row_h, box_sz, font_sc = 50, 40, 0.70
    else
        row_h, box_sz, font_sc = 40, 32, 0.62
    end
    local header_h = 148
    local max_win_h = sh - 80
    local fits_without_scroll = (header_h + (n * row_h) + 74 + 24) <= max_win_h
    local footer_h = fits_without_scroll and 74 or 100
    local max_list_h = max_win_h - header_h - footer_h - 12
    local visible_rows = math.max(1, math.floor(max_list_h / row_h))
    if visible_rows >= n then
        visible_rows = n
    end
    local max_scroll = math.max(0, n - visible_rows)
    local viewport_h = visible_rows * row_h
    local win_h = fits_without_scroll
        and math.min(max_win_h, header_h + (n * row_h) + footer_h + 24)
        or (header_h + viewport_h + footer_h + 16)
    return {
        n            = n,
        row_h        = row_h,
        box_sz       = box_sz,
        font_sc      = font_sc,
        header_h     = header_h,
        footer_h     = footer_h,
        visible_rows = visible_rows,
        max_scroll   = max_scroll,
        viewport_h   = viewport_h,
        win_h        = win_h,
    }
end

local function get_podium_layout()
    local n = #(App.podium_sorted or {})
    local panel_h = 460
    local top_pad = 22
    local footer_h = 66
    local list_h = panel_h - top_pad - footer_h
    if n <= MAX_NATIVE_CARS then
        local two_col = (n > 8)
        local col_count = two_col and 2 or 1
        local rows_per_col = math.ceil(n / col_count)
        local row_h = math.min(44, math.floor((panel_h - 90) / math.max(1, rows_per_col)))
        return {
            n            = n,
            panel_h      = panel_h,
            top_pad      = top_pad,
            list_h       = panel_h - 90,
            scrollable   = false,
            col_count    = col_count,
            rows_total   = rows_per_col,
            visible_rows = rows_per_col,
            max_scroll   = 0,
            row_h        = row_h,
            box_sz       = math.min(34, row_h - 6),
            font_sc      = two_col and 0.60 or 0.70,
        }
    end
    local row_h = 44
    local visible_rows = math.max(1, math.floor(list_h / row_h))
    local rows_total = math.ceil(n / 2)
    local max_scroll = math.max(0, rows_total - visible_rows)
    return {
        n            = n,
        panel_h      = panel_h,
        top_pad      = top_pad,
        list_h       = visible_rows * row_h,
        scrollable   = true,
        col_count    = 2,
        rows_total   = rows_total,
        visible_rows = visible_rows,
        max_scroll   = max_scroll,
        row_h        = row_h,
        box_sz       = 34,
        font_sc      = 0.60,
    }
end

local function draw_scrollbar(x, y, w, h, scroll_px, max_scroll_px, visible_ratio, tr, tg, tb)
    if max_scroll_px <= 0 then return end
    ml.draw_rect(x, y, w, h, 24, 28, 42, 180)
    local thumb_h = math.max(28, math.floor(h * clamp(visible_ratio, 0.1, 1.0)))
    local frac = clamp(scroll_px / max_scroll_px, 0, 1)
    local thumb_y = y + math.floor((h - thumb_h) * frac)
    ml.draw_rect(x, thumb_y, w, thumb_h, tr, tg, tb, 230)
end

function UI.draw_post_race_standings(dt)
    if not ensure_gui_utility() then return end
    local sw, sh = ml.get_screen_size()
    local tr, tg, tb = get_theme_rgb()

    local lay     = get_standings_layout(sh)
    local n       = lay.n
    local row_h   = lay.row_h
    local box_sz  = lay.box_sz
    local font_sc = lay.font_sc
    local win_w   = math.min(1260, sw - 120)
    local win_h   = lay.win_h
    local wx      = (sw - win_w) / 2
    local wy      = (sh - win_h) / 2
    local scrollable = (lay.max_scroll > 0)

    App.standings_scroll_row = clamp(App.standings_scroll_row or 0, 0, lay.max_scroll)
    local target_scroll_px = App.standings_scroll_row * row_h
    local lerp_rate = math.min(1.0, (dt or 0.016) * 12.0)
    App.standings_scroll_visual = (App.standings_scroll_visual or 0) + (target_scroll_px - (App.standings_scroll_visual or 0)) * lerp_rate
    if math.abs(target_scroll_px - App.standings_scroll_visual) < 0.5 then
        App.standings_scroll_visual = target_scroll_px
    end

    -- Full-screen dim backdrop so background cars never distract while results are locked
    ml.draw_rect(0, 0, sw, sh, 6, 8, 14, 175)
    ml.draw_rect(wx - 10, wy - 10, win_w + 20, win_h + 20, 12, 15, 24, 225)
    draw_frame(wx, wy, win_w, win_h, tr, tg, tb, 255, 1.0)

    -- Header
    local disp_stage = (App.state == "POST_RACE_FINAL" or App.state == "STAGE_TRANSITION_FADE") and math.max(1, App.stage_index - 1) or App.stage_index
    local st = App.stages[disp_stage]
    local is_final_stage = (disp_stage >= #App.stages)

    draw_centered_sprite_text(sw / 2, wy + 18, App.cup_name, 255, 215, 70, 255, 0.92)
    if App.last_stage_skipped then
        draw_centered_sprite_text(sw / 2, wy + 58, Locale.t("stage_skipped"), 255, 145, 90, 255, 0.74)
    elseif is_final_stage then
        draw_centered_sprite_text(sw / 2, wy + 58, Locale.t("stage_final_banner"), 110, 255, 140, 255, 0.76)
    else
        draw_centered_sprite_text(sw / 2, wy + 58, Locale.t("stage_header", disp_stage, #App.stages, st and st.name or ""), 220, 235, 255, 255, 0.72)
    end

    -- Column headers
    local col_pos   = wx + 32
    local col_box   = wx + 92
    local col_name  = wx + 92 + box_sz + 18
    local col_race  = wx + math.floor(win_w * 0.54)
    local col_time  = wx + math.floor(win_w * 0.62)
    local col_pts   = wx + math.floor(win_w * 0.80)
    local col_add   = wx + math.floor(win_w * 0.885)
    local hdr_y     = wy + 106

    draw_ui_text(col_pos,  hdr_y, Locale.ts("col_pos"),   160, 200, 255, 255, 0.62)
    draw_ui_text(col_name, hdr_y, Locale.ts("col_racer"), 160, 200, 255, 255, 0.62)
    draw_ui_text(col_race, hdr_y, Locale.ts("col_race"),  160, 200, 255, 255, 0.62)
    draw_ui_text(col_time, hdr_y, Locale.ts("col_time"),  160, 200, 255, 255, 0.62)
    draw_ui_text(col_pts,  hdr_y, Locale.ts("col_pts"),   160, 200, 255, 255, 0.62)
    draw_ui_text(col_add,  hdr_y, Locale.ts("col_add"),   160, 200, 255, 255, 0.62)

    -- Rows (smooth visual_slot interpolation inside clipped viewport when scrollable)
    local list_top   = wy + lay.header_h
    local viewport_h = lay.viewport_h
    local row_bg_w   = scrollable and (win_w - 54) or (win_w - 40)

    if scrollable and ml.set_clip_rect then
        ml.set_clip_rect(wx + 16, list_top, win_w - 36, viewport_h)
    end

    for _, row in ipairs(App.standings_rows) do
        row.visual_slot = row.visual_slot + (row.cur_rank - row.visual_slot) * lerp_rate
        local ry = list_top + (row.visual_slot - 1) * row_h - (scrollable and App.standings_scroll_visual or 0)

        if (not scrollable) or (ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4) then
            local entry = row.entry

            -- Row background highlight for humans
            if entry.is_human then
                local pc = PLAYER_RGB[entry.player_id] or { 90, 180, 255 }
                ml.draw_rect(wx + 20, ry + 2, row_bg_w, row_h - 4, pc[1], pc[2], pc[3], 55)
            else
                ml.draw_rect(wx + 20, ry + 2, row_bg_w, row_h - 4, 30, 36, 52, 95)
            end

            local text_y = ry + (row_h - 24) / 2
            local rc = get_standing_rank_color(row.cur_rank)
            local delta = row.prev_rank - row.cur_rank
            local pos_str = rc.hex .. tostring(row.cur_rank)
            if delta > 0 then
                pos_str = pos_str .. " {55FF77}+" .. tostring(delta) .. "{FFFFFF}"
            elseif delta < 0 then
                pos_str = pos_str .. " {FF6666}" .. tostring(delta) .. "{FFFFFF}"
            end

            draw_ui_text(col_pos, text_y, pos_str, 255, 255, 255, 255, font_sc)
            draw_carbox_by_model(entry.model_id, col_box, ry + (row_h - box_sz) / 2, box_sz, box_sz, 255, 255, 255, 255)

            local name_str
            if entry.is_human then
                local pcol = PLAYER_COLORS[entry.player_id] or "{FFFFFF}"
                name_str = pcol .. "[P" .. tostring(entry.player_id) .. "] " .. rc.hex .. entry.name
            else
                name_str = rc.hex .. entry.name
            end
            draw_ui_text(col_name, text_y, sprite_safe(name_str), 255, 255, 255, 255, font_sc)

            local rrank_str = row.race_rank and ("#" .. tostring(row.race_rank)) or "--"
            draw_ui_text(col_race, text_y, rrank_str, 220, 220, 220, 255, font_sc)

            local time_str = row.finish_time and format_time(row.finish_time, row.is_estimated) or "--:--.---"
            local tc_r, tc_g, tc_b = row.is_estimated and 210 or 235, row.is_estimated and 195 or 235, row.is_estimated and 140 or 235
            draw_ui_text(col_time, text_y, time_str, tc_r, tc_g, tc_b, 255, font_sc * 0.92)

            draw_ui_text(col_pts, text_y, tostring(row.display_points), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)

            if row.pending_points > 0 then
                draw_ui_text(col_add, text_y, "+" .. tostring(row.pending_points), 95, 255, 125, 255, font_sc)
            elseif (App.state == "POST_RACE_FINAL" or App.state == "STAGE_TRANSITION_FADE") and row.awarded_points > 0 then
                draw_ui_text(col_add, text_y, "(+" .. tostring(row.awarded_points) .. ")", 150, 210, 160, 255, font_sc * 0.88)
            else
                draw_ui_text(col_add, text_y, "+0", 140, 140, 150, 255, font_sc * 0.88)
            end
        end
    end

    if scrollable and ml.clear_clip_rect then
        ml.clear_clip_rect()
    end

    if scrollable then
        draw_scrollbar(
            wx + win_w - 24, list_top + 2, 7, viewport_h - 4,
            App.standings_scroll_visual, lay.max_scroll * row_h,
            lay.visible_rows / math.max(1, n),
            230, 194, 0
        )
        local first_vis = App.standings_scroll_row + 1
        local last_vis  = math.min(n, App.standings_scroll_row + lay.visible_rows)
        draw_centered_sprite_text(sw / 2, wy + win_h - 84, Locale.t("scroll_hint", first_vis, last_vis, n), 175, 215, 255, 255, 0.58)
    end

    -- Footer prompt
    local foot_y = wy + win_h - 50
    local prompt
    if App.state == "POST_RACE_PRE_TALLY" then
        prompt = Locale.t("prompt_award")
    elseif App.state == "POST_RACE_TALLYING" then
        prompt = Locale.t("prompt_tallying")
    else
        local next_st = App.stages[App.stage_index]
        if next_st then
            prompt = Locale.t("prompt_next_track", next_st.name)
        else
            prompt = Locale.t("prompt_to_podium")
        end
    end
    draw_centered_sprite_text(sw / 2, foot_y, prompt, 255, 225, 85, 255, 0.74)
end

function UI.draw_podium_overlay(dt)
    if not ensure_gui_utility() then return end
    local sw, sh = ml.get_screen_size()
    local tr, tg, tb = get_theme_rgb()
    local sorted = App.podium_sorted or {}
    local champ  = sorted[1]

    -- Compact top celebration banner (leaves middle 3D podium clear)
    local top_w = math.min(1040, sw - 120)
    local top_x = (sw - top_w) / 2
    ml.draw_rect(top_x - 6, 18, top_w + 12, 92, 12, 15, 24, 195)
    draw_frame(top_x, 22, top_w, 84, 230, 194, 0, 255, 0.9)
    draw_centered_sprite_text(sw / 2, 32, App.cup_name .. " - " .. Locale.t("podium_title"), 255, 225, 80, 255, 0.78)
    if champ then
        draw_centered_sprite_text(sw / 2, 68, Locale.t("podium_champion", champ.name), 255, 255, 255, 255, 0.86)
    end

    -- 2D Gold / Silver / Bronze Podium Cards when running on custom frontends
    if not App.podium_is_3d then
        local podium_cfg = {
            { place = 2, label = Locale.t("place_2nd"), col = { 200, 210, 225 }, offset_x = -290, offset_y = 54, h = 270 },
            { place = 1, label = Locale.t("place_1st"), col = { 240, 200,  40 }, offset_x =    0, offset_y = 14, h = 310 },
            { place = 3, label = Locale.t("place_3rd"), col = { 205, 130,  70 }, offset_x =  290, offset_y = 84, h = 240 },
        }
        local base_y = 128
        for _, cfg in ipairs(podium_cfg) do
            local r = sorted[cfg.place]
            if r then
                local cw = 250
                local cx = (sw / 2) + cfg.offset_x - (cw / 2)
                local cy = base_y + cfg.offset_y
                ml.draw_rect(cx - 4, cy - 4, cw + 8, cfg.h + 8, 16, 20, 32, 205)
                draw_frame(cx, cy, cw, cfg.h, cfg.col[1], cfg.col[2], cfg.col[3], 255, 1.0)
                draw_centered_sprite_text(cx + cw / 2, cy + 16, cfg.label, cfg.col[1], cfg.col[2], cfg.col[3], 255, 0.95)
                draw_carbox_by_model(r.model_id, cx + (cw - 110) / 2, cy + 58, 110, 110, 255, 255, 255, 255)
                draw_centered_sprite_text(cx + cw / 2, cy + 178, r.name, 255, 255, 255, 255, 0.72)
                draw_centered_sprite_text(cx + cw / 2, cy + 210, string.format("%d %s", r.points, Locale.t("pts_short")), 255, 225, 90, 255, 0.68)
            end
        end
    end

    -- Full Final Standings Overlay (lower ~44% of screen so 3D podium stays unobstructed)
    local lay     = get_podium_layout()
    local panel_w = math.min(1340, sw - 100)
    local panel_h = lay.panel_h
    local panel_x = (sw - panel_w) / 2
    local panel_y = sh - panel_h - 24

    ml.draw_rect(panel_x - 8, panel_y - 8, panel_w + 16, panel_h + 16, 12, 15, 24, 210)
    draw_frame(panel_x, panel_y, panel_w, panel_h, tr, tg, tb, 255, 0.9)

    local n          = lay.n
    local scrollable = lay.scrollable
    local col_count  = lay.col_count
    local row_h      = lay.row_h
    local box_sz     = lay.box_sz
    local font_sc    = lay.font_sc
    local list_top   = panel_y + lay.top_pad
    local inner_w    = scrollable and (panel_w - 74) or (panel_w - 60)
    local col_w      = math.floor(inner_w / col_count)

    App.podium_scroll_row = clamp(App.podium_scroll_row or 0, 0, lay.max_scroll)
    local target_scroll_px = App.podium_scroll_row * row_h
    local lerp_rate = math.min(1.0, (dt or 0.016) * 14.0)
    App.podium_scroll_visual = (App.podium_scroll_visual or 0) + (target_scroll_px - (App.podium_scroll_visual or 0)) * lerp_rate
    if math.abs(target_scroll_px - App.podium_scroll_visual) < 0.5 then
        App.podium_scroll_visual = target_scroll_px
    end

    if scrollable and ml.set_clip_rect then
        ml.set_clip_rect(panel_x + 18, list_top, panel_w - 44, lay.list_h)
    end

    for idx, entry in ipairs(sorted) do
        local c_idx, r_idx
        if scrollable then
            -- Row-major 2-column order so ranks 1..16 appear at the top and scrolling down reveals 17..30
            r_idx = math.floor((idx - 1) / 2) + 1
            c_idx = (idx - 1) % 2
        elseif col_count == 2 then
            local rows_per_col = lay.rows_total
            c_idx = (idx > rows_per_col) and 1 or 0
            r_idx = (idx > rows_per_col) and (idx - rows_per_col) or idx
        else
            c_idx = 0
            r_idx = idx
        end

        local rx = panel_x + 26 + c_idx * (col_w + 12)
        local ry = list_top + (r_idx - 1) * row_h - (scrollable and App.podium_scroll_visual or 0)

        if (not scrollable) or (ry + row_h >= list_top - 4 and ry <= list_top + lay.list_h + 4) then
            if entry.is_human then
                local pc = PLAYER_RGB[entry.player_id] or { 90, 180, 255 }
                ml.draw_rect(rx, ry + 1, col_w - 8, row_h - 3, pc[1], pc[2], pc[3], 55)
            else
                ml.draw_rect(rx, ry + 1, col_w - 8, row_h - 3, 28, 34, 48, 95)
            end

            local ty = ry + (row_h - 20) / 2
            local rc = get_standing_rank_color(idx)
            draw_ui_text(rx + 8, ty, string.format("%2d.", idx), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)
            draw_carbox_by_model(entry.model_id, rx + 54, ry + (row_h - box_sz) / 2, box_sz, box_sz, 255, 255, 255, 255)

            local label
            if entry.is_human then
                local pcol = PLAYER_COLORS[entry.player_id] or "{FFFFFF}"
                label = pcol .. "[P" .. tostring(entry.player_id) .. "] " .. rc.hex .. entry.name
            else
                label = rc.hex .. entry.name
            end
            draw_ui_text(rx + 54 + box_sz + 12, ty, sprite_safe(label), 255, 255, 255, 255, font_sc)

            local stats = string.format("%d %s  (%d%s)", entry.points, Locale.t("pts_short"), entry.wins, Locale.t("col_wins"))
            local sw_txt = measure_ui_text(sprite_safe(stats), font_sc) or 0
            draw_ui_text(rx + col_w - 20 - sw_txt, ty, sprite_safe(stats), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)
        end
    end

    if scrollable and ml.clear_clip_rect then
        ml.clear_clip_rect()
    end

    if scrollable and lay.max_scroll > 0 then
        draw_scrollbar(
            panel_x + panel_w - 24, list_top + 2, 7, lay.list_h - 4,
            App.podium_scroll_visual, lay.max_scroll * row_h,
            lay.visible_rows / math.max(1, lay.rows_total),
            230, 194, 0
        )
        local first_vis = App.podium_scroll_row * 2 + 1
        local last_vis  = math.min(n, (App.podium_scroll_row + lay.visible_rows) * 2)
        draw_centered_sprite_text(sw / 2, panel_y + panel_h - 46, Locale.t("podium_hint_scroll", first_vis, last_vis, n), 255, 225, 85, 255, 0.66)
    else
        draw_centered_sprite_text(sw / 2, panel_y + panel_h - 46, Locale.t("podium_hint"), 255, 225, 85, 255, 0.72)
    end
end

function UI.draw_stage_transition_fade(dt)
    if App.fade_source == "prestart" then
        UI.draw_prestart_settings()
    elseif App.fade_source == "standings" then
        UI.draw_post_race_standings(dt)
    end
    local sw, sh = ml.get_screen_size()
    local t = clamp(App.fade_timer or 0, 0, FADE_SECONDS)
    local progress = clamp(t / FADE_SECONDS, 0, 1)
    local alpha = math.floor(progress * 255)
    ml.draw_rect(0, 0, sw, sh, 0, 0, 0, alpha)

    local fade_out_start = math.max(FADE_TEXT_IN_SECONDS, FADE_SECONDS - FADE_TEXT_OUT_SECONDS)
    local txt_factor
    if t < FADE_TEXT_IN_SECONDS then
        txt_factor = clamp(t / FADE_TEXT_IN_SECONDS, 0, 1)
    elseif t <= fade_out_start then
        txt_factor = 1
    else
        txt_factor = clamp((FADE_SECONDS - t) / FADE_TEXT_OUT_SECONDS, 0, 1)
    end

    local txt_alpha = math.floor(txt_factor * 255)
    if txt_alpha > 0 then
        local next_st = App.stages[App.stage_index]
        local msg = next_st and Locale.t("loading_next_track", next_st.name) or Locale.t("loading_podium")
        draw_centered_sprite_text(sw / 2, sh / 2 - 18, msg, 255, 225, 95, txt_alpha, 0.90)
    end
end

-- ################################################################################################################################ --
-- INPUT HANDLERS FOR CUSTOM SCREENS
-- ################################################################################################################################ --

local function handle_prestart_key(key, action)
    if ml.time_now() < App.input_unlock_time then return end

    if is_back_input(key, action) then
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        SettingsBackup.set_track_sfx_muted(false)
        -- Return cleanly to GUI 3 (Difficulty) after Esc settles so RVGL resets its split-screen player counter cleanly
        schedule_menu_transition(60, function()
            ml.set_game_mode(15)
            App.state = "SELECT_DIFFICULTY"
            ml.open_gui(3)
            log_info("Returned from PRE_START_SETTINGS to GUI 3")
        end)
        return
    end

    if is_up_input(key, action) then
        App.prestart_cursor = ((App.prestart_cursor - 2) % 7) + 1
        ml.play_2d_sound(SFX.NAV, 100)
        return
    end

    if is_down_input(key, action) then
        App.prestart_cursor = (App.prestart_cursor % 7) + 1
        ml.play_2d_sound(SFX.NAV, 100)
        return
    end

    local dir = 0
    if is_left_input(key, action) then dir = -1
    elseif is_right_input(key, action) then dir = 1 end

    if dir ~= 0 then
        local c = App.prestart_cursor
        if c == 1 then
            local max_cpu = MAX_TOTAL_CARS - App.player_count
            App.opt_cpu_count = clamp(App.opt_cpu_count + dir, 0, max_cpu)
        elseif c == 2 then
            App.opt_laps_override = clamp(App.opt_laps_override + dir, 0, MAX_LAPS_OVERRIDE)
        elseif c == 3 then
            local total = math.max(1, #App.point_schemes)
            App.opt_scheme_idx = ((App.opt_scheme_idx - 1 + dir) % total) + 1
        elseif c == 4 then
            App.opt_pickups = not App.opt_pickups
        elseif c == 5 then
            local avail = get_available_cpu_class_indices()
            local pos = 1
            for i = 1, #avail do
                if avail[i] == App.opt_cpu_class_idx then
                    pos = i
                    break
                end
            end
            local next_pos = ((pos - 1 + dir) % #avail) + 1
            App.opt_cpu_class_idx = avail[next_pos]
        elseif c == 6 then
            App.opt_allow_custom = not App.opt_allow_custom
            if App.opt_cpu_class_idx == 9 and not is_superpro_class_available() then
                App.opt_cpu_class_idx = 8 -- Fall back Super Pro -> Pro when switching to Stock Only
            end
        end
        ml.play_2d_sound(SFX.NAV, 100)
        return
    end

    if is_accept_input(key, action) then
        if App.prestart_cursor == 7 then
            if not App.cup_data or #App.cup_data.stages == 0 then
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                return
            end
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            local scheme = App.point_schemes[App.opt_scheme_idx] or App.point_schemes[1]
            App.cup_name          = App.cup_data.name
            App.cup_folder        = App.cup_data.folder
            App.stages            = App.cup_data.stages
            App.stage_index       = 1
            App.active_points     = scheme and scheme.points or { 10, 6, 4, 3, 2, 1 }
            App.point_scheme_name = scheme and scheme.name or ""
            RosterManager.build()
            App.fade_timer  = 0
            App.fade_source = "prestart"
            App.state       = "STAGE_TRANSITION_FADE"
        else
            -- Convenience: pressing Enter on a setting advances cursor toward Start
            App.prestart_cursor = math.min(7, App.prestart_cursor + 1)
            ml.play_2d_sound(SFX.NAV, 100)
        end
    end
end

-- ################################################################################################################################ --
-- MODLOADER CALLBACKS
-- ################################################################################################################################ --

function init()
    math.randomseed(math.floor((ml.time_now() or 1) * 1000))
    local gui_ok  = ensure_gui_utility()
    local font_ok = check_game_sprite_font()
    if not gui_ok then
        log_info("ERROR: CustomGuiUtility shared functions not found! Ensure custom_gui_utility.lua is installed.")
    elseif font_ok then
        log_info("Split-Screen Championship loaded cleanly (CustomGuiUtility & gfx/font.bmp ready).")
    else
        log_info("Split-Screen Championship loaded (CustomGuiUtility ready; using built-in ml.draw_text() fallback font).")
    end
end

function on_level_start()
    if ml.is_in_race() == false and ml.get_game_mode() == 10 then
        -- Returned to Frontend
        SettingsBackup.restore_pause_patch()
        SettingsBackup.set_track_sfx_muted(false)

        if App.state == "RETURNING_TO_PODIUM" then
            Podium.begin()
        elseif App.state == "RACING" or App.state == "WAITING_FOR_CONFIRM" or App.state == "LOADING_RACE" then
            -- Mid-race Quit to Main Menu: do NOT score abandoned race, preserve last saved checkpoint
            log_info("Detected mid-race quit to frontend; preserving last saved checkpoint.")
            SettingsBackup.restore_game_settings(false)
            App.state = "IDLE"
        end
    end
end

function on_race_start()
    if App.state == "LOADING_RACE" or App.state == "RACING" then
        App.state             = "RACING"
        App.race_processed    = false
        App.race_finish_times = {}
        App.race_finish_order = {}
        App.race_finish_ranks = {}
        App.race_finish_src   = {}
        App.race_finish_seq   = 0
        App.race_max_zone     = 1
        App.race_last_zone    = {}
        App.all_cars_finished = false
        SettingsBackup.restore_pause_patch()
        SettingsBackup.set_standings_override(false)

        ml.enable_hud(true)
        ml.set_race_laps(App.race_laps)
        local extended_slots = RosterManager.spawn_extended_cars()
        RosterManager.enforce_in_race()
        RosterManager.apply_starting_grid(extended_slots)
    end
end

function on_car_lap_complete(car_id, new_lap)
    if App.state ~= "RACING" and App.state ~= "WAITING_FOR_CONFIRM" then return end
    if type(new_lap) ~= "number" then return end
    if new_lap > App.race_laps then
        record_car_finish(car_id, "lap_cb")
    end
end

function on_car_track_zone_change(car_id, old_zone, new_zone, valid_zone)
    if App.state ~= "RACING" and App.state ~= "WAITING_FOR_CONFIRM" then return end
    if type(valid_zone) == "number" and valid_zone >= 0 then
        App.race_last_zone[car_id] = valid_zone
        if valid_zone > App.race_max_zone then
            App.race_max_zone = valid_zone
        end
    end
end

function on_gui_response(gui_id, response)
    MenuFlow.on_gui_response(gui_id, response)
end

function on_key_pressed(key, action, player_id)
    if ml.is_in_loading_screen() then return end

    if App.state == "PRE_START_SETTINGS" then
        handle_prestart_key(key, action)
        return
    end

    if App.state == "WAITING_FOR_CONFIRM" then
        if ml.time_now() >= App.input_unlock_time and is_accept_input(key, action) then
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            compute_standings_rows_and_open_pre_tally(false)
        end
        return
    end

    if App.state == "POST_RACE_PRE_TALLY" or App.state == "POST_RACE_TALLYING" or App.state == "POST_RACE_FINAL" then
        local scroll_delta = 0
        if is_up_input(key, action) then scroll_delta = -1
        elseif is_down_input(key, action) then scroll_delta = 1
        elseif is_left_input(key, action) then scroll_delta = -6
        elseif is_right_input(key, action) then scroll_delta = 6 end

        if scroll_delta ~= 0 then
            local _, sh = ml.get_screen_size()
            local lay = get_standings_layout(sh or 1080)
            if lay.max_scroll > 0 then
                local next_row = clamp((App.standings_scroll_row or 0) + scroll_delta, 0, lay.max_scroll)
                if next_row ~= App.standings_scroll_row then
                    App.standings_scroll_row = next_row
                    ml.play_2d_sound(SFX.NAV, 80)
                end
            end
            return
        end

        if ml.time_now() >= App.input_unlock_time and is_accept_input(key, action) then
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            if App.state == "POST_RACE_PRE_TALLY" then
                App.state = "POST_RACE_TALLYING"
                App.tally_timer = 0
                App.input_unlock_time = ml.time_now() + 0.30
            elseif App.state == "POST_RACE_TALLYING" then
                finalize_tally()
            else
                App.fade_timer  = 0
                App.fade_source = "standings"
                App.state       = "STAGE_TRANSITION_FADE"
            end
        end
        return
    end

    if App.state == "PODIUM_CEREMONY" then
        local scroll_delta = 0
        if is_up_input(key, action) then scroll_delta = -1
        elseif is_down_input(key, action) then scroll_delta = 1
        elseif is_left_input(key, action) then scroll_delta = -4
        elseif is_right_input(key, action) then scroll_delta = 4 end

        if scroll_delta ~= 0 then
            local lay = get_podium_layout()
            if lay.max_scroll > 0 then
                local next_row = clamp((App.podium_scroll_row or 0) + scroll_delta, 0, lay.max_scroll)
                if next_row ~= App.podium_scroll_row then
                    App.podium_scroll_row = next_row
                    ml.play_2d_sound(SFX.NAV, 80)
                end
            end
            return
        end

        if ml.time_now() >= App.input_unlock_time and (is_accept_input(key, action) or is_back_input(key, action)) then
            Podium.exit_to_main_menu()
        end
        return
    end
end

function update(dt)
    if ml.is_in_loading_screen() then return end

    -- Frontend Menu Flow
    if not ml.is_in_race() then
        if App.state == "PODIUM_CEREMONY" then
            Podium.update(dt)
            UI.draw_podium_overlay(dt)
            return
        end

        if App.state == "STAGE_TRANSITION_FADE" then
            if ml.get_gui() ~= -1 then
                ml.close_gui()
            end
            App.fade_timer = App.fade_timer + (dt or 0)
            UI.draw_stage_transition_fade(dt)
            if App.fade_timer >= FADE_SECONDS then
                App.fade_source = nil
                start_current_stage()
            end
            return
        end

        MenuFlow.update_frontend()

        if App.state == "PRE_START_SETTINGS" then
            UI.draw_prestart_settings()
        end
        return
    end

    -- In-Race Flow
    if App.state == "RACING" then
        MenuFlow.update_pause_menu()
        poll_newly_finished_cars()

        -- Check if all human players have finished
        local all_humans_done = true
        for p = 0, App.player_count - 1 do
            local lap = ml.get_car_lap(p) or 0
            if lap <= App.race_laps and App.race_finish_times[p] == nil then
                all_humans_done = false
                break
            end
        end

        if all_humans_done then
            SettingsBackup.restore_pause_patch()
            local roster_done = are_all_roster_cars_finished()
            if #App.roster > MAX_NATIVE_CARS then
                App.all_cars_finished = roster_done
            else
                App.all_cars_finished = roster_done or (ml.is_race_finished(true) == true)
            end
            App.state             = "WAITING_FOR_CONFIRM"
            App.input_unlock_time = ml.time_now() + DEBOUNCE_SECONDS
        end
        return
    end

    if App.state == "WAITING_FOR_CONFIRM" then
        poll_newly_finished_cars()
        -- Suppress RVGL's post-race pause/end menu so Enter/FIRE cannot accidentally trigger Restart/Quit
        if ml.get_gui() == 1 then
            ml.close_gui()
        end
        if are_all_roster_cars_finished() or (#App.roster <= MAX_NATIVE_CARS and ml.is_race_finished(true)) then
            App.all_cars_finished = true
        end
        UI.draw_waiting_for_confirm_prompt()
        return
    end

    if App.state == "STAGE_TRANSITION_FADE" then
        if ml.get_gui() == 1 then
            ml.close_gui()
        end
        App.fade_timer = App.fade_timer + (dt or 0)
        UI.draw_stage_transition_fade(dt)
        if App.fade_timer >= FADE_SECONDS then
            SettingsBackup.set_standings_override(false)
            if App.stage_index <= #App.stages then
                start_current_stage()
            else
                App.state = "RETURNING_TO_PODIUM"
                ml.quit_race()
            end
        end
        return
    end

    if App.state == "POST_RACE_PRE_TALLY" or App.state == "POST_RACE_TALLYING" or App.state == "POST_RACE_FINAL" then
        if ml.get_gui() == 1 then
            ml.close_gui()
        end

        if App.state == "POST_RACE_TALLYING" then
            App.tally_timer = App.tally_timer + (dt or 0)
            if App.tally_timer >= TALLY_TICK_SECONDS then
                App.tally_timer = App.tally_timer - TALLY_TICK_SECONDS
                local any_left = false
                local ticked   = false
                for _, row in ipairs(App.standings_rows) do
                    if row.pending_points > 0 then
                        row.pending_points = row.pending_points - 1
                        row.display_points = row.display_points + 1
                        ticked = true
                        if row.pending_points > 0 then any_left = true end
                    end
                end
                if ticked then
                    ml.play_2d_sound(SFX.NAV, 80)
                    sort_standings_rows_live()
                end
                if not any_left then
                    finalize_tally()
                end
            end
        end

        UI.draw_post_race_standings(dt)
        return
    end
end

function on_profile_change(previous_profile, current_profile)
    log_info(string.format("Profile changed: '%s' -> '%s'; resetting championship state.",
        tostring(previous_profile), tostring(current_profile)))
    SettingsBackup.restore_all()
    App.state             = "IDLE"
    App.fade_source       = nil
    App.pending_save      = nil
    App.active_yesno_mode = nil
    App.gui20_remember    = false
end

function on_quit()
    SettingsBackup.restore_all()
end

function shutdown()
    SettingsBackup.restore_all()
end
