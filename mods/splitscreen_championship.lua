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
-- PODIUM CEREMONY STATIC TUNING CONFIGURATION (PODIUM_CONFIG)
-- All non-obvious coordinates, tilts/yaws (in degrees), offsets, drop physics, timings, VFX/trophy toggles, and editable text
-- templates are centralized here for easy tuning & hot-reload (Ctrl+M in rvgl.exe -dev).
-- Coordinate convention: RVGL uses negative-Y as UP (smaller Y = higher).
-- Use F6 (Free-Cam), F7 (Log to modloader.log), and F8 (Mock Podium Preview) in rvgl.exe -dev to calibrate stock frontend values.
-- ################################################################################################################################ --

local PODIUM_CONFIG = {
    -- Camera look-at conversion & calibration options
    camera = {
        invert_pitch       = false, -- Flip if set_camera_angles pitch sign is inverted on your setup
        yaw_offset_deg     = 0,     -- Yaw axis alignment offset in degrees (0 = +Z forward)
        focus_log_distance = 500,   -- Forward distance used by F7 logger to compute Focus from camera angles
    },

    -- 1. Stock frontend ("levels/frontend") calibrated CAMPOS cameras (IDs 18..22)
    stock_campos = {
        PODIUMSTART = { eye = { -1138.3, -651.8, 1251.7 }, focus = { -1471.8, -795.3, 1595.5 } },
        PODIUM      = { eye = {  -938.9, -761.7, 1027.5 }, focus = { -1270.7, -903.0, 1373.8 } },
        PODIUMVIEW1 = { eye = { -1474.8, -553.8, 1429.2 }, focus = { -1680.9, -708.2, 1857.7 } },
        PODIUMVIEW2 = { eye = { -1630.8, -469.4, 1196.4 }, focus = { -1836.9, -623.8, 1625.0 } },
        PODIUMVIEW3 = { eye = { -1339.0, -375.2, 1663.6 }, focus = { -1545.1, -529.6, 2092.2 } },
    },

    -- 2. Stock frontend ("levels/frontend") car pedestal positions & orientations (1st, 2nd, 3rd)
    -- Angles are in degrees (converted internally via math.rad). Fine-tune x/y/z & yaw/pitch/roll here.
    stock_pedestals = {
        [1] = { x = -1632.3, y = -602.8, z = 1739.8, yaw_deg = 170.7, pitch_deg = 0.0, roll_deg = 0.0 },
        [2] = { x = -1799.8, y = -528.2, z = 1569.9, yaw_deg = 170.7, pitch_deg = 0.0, roll_deg = 0.0 },
        [3] = { x = -1465.6, y = -450.9, z = 1936.4, yaw_deg = 170.7, pitch_deg = 0.0, roll_deg = 0.0 },
    },

    -- 3. Native-gravity car drop (AI disabled via controller=0 + drive-torque fallback; vertical Y free)
    car_drop = {
        spawn_y_offset     = 0,     -- Extra Y offset added to stock_pedestals.y on spawn (negative = higher)
        max_xz_drift       = 20,    -- Safety drift guard (units): only re-centers X/Z if car slides past this threshold (0 = always lock)
        lock_angles        = false, -- Keep false so landed car settles naturally on suspension with zero flicker
        settle_timeout_sec = 1.60,  -- Max wait before treating car as landed for two-step skip
    },

    -- 4. 3D Cup Trophy (Object ID 48) in Stage 6.8 (1st place)
    trophy = {
        enabled          = true,  -- Set false to hide/disable the 3D Cup object completely
        variant_override = 3,   -- nil = auto cup tier (0=Bronze, 1=Silver, 2=Gold, 3=Platinum; custom=3); or force 0..3
        absolute_pos     = { -1495.0, -291.6, 1769.8 }, -- Stock frontend Cup resting pos
        start_y_offset   = -220,  -- Spawn offset along Y above final resting spot (negative = higher)
        drop_speed       = 250,   -- Smooth vertical descent speed (units/sec)
        yaw_deg          = 270,   -- Fine-tune yaw offset in degrees added to auto-facing PODIUM camera yaw (e.g. -90/0/90/180)
        pitch_deg        = 0,     -- Keep 0 so trophy stands upright on podium
        roll_deg         = 0,     -- Keep 0 so trophy stands upright on podium
    },

    -- 5. Celebratory background VFX (Spark Generator ID 16 & Fireworks ID 19)
    vfx = {
        enabled                 = true, -- Master toggle for podium 3D VFX
        sparks_on_land          = true, -- Wait for car to land on pedestal, then spawn sparks behind it
        sparks_back_dist        = 80,   -- Distance behind the car along its rear axis (-sin(yaw), -cos(yaw)); 0 = car center
        sparks_offset           = { x = 0, y = 0, z = 0 }, -- Optional extra world-space offset (+Y = lower)
        sparks_angles_deg       = { yaw = 0, pitch = -90, roll = 0 }, -- -90 deg aims emitter straight UP (-Y in RVGL)
        sparks_context_by_place = {
            [1] = { 0, 240, 60, 200 }, -- 1st place: Type=0 (SPARK), Spd=240, Var=60, Freq=200
            [2] = { 0, 240, 60, 100 }, -- 2nd place: Type=0 (SPARK), Spd=240, Var=60, Freq=100
            [3] = { 0, 240, 60,  20 }, -- 3rd place: Type=0 (SPARK), Spd=240, Var=60, Freq=20
        },
        sparks_context          = nil,  -- Fallback context if sparks_context_by_place[place] is nil
        -- Random sphere Fireworks (Object ID 19):
        -- 3D stock frontend: from 1st reveal number ("3rd") until last Stage 9 message appears
        -- 2D custom frontend: from 2D podium cards screen until last Stage 9 message appears (centered in front of camera)
        fireworks_enabled       = true,
        fireworks_center        = { -1729.0, -463.0, 1852.0 }, -- Stock frontend sphere center
        fireworks_radius        = 200.0, -- Sphere radius around center (tunable)
        fireworks_2d_cam_dist   = 380.0, -- 2D custom frontend: sphere center distance in front of live camera
        fireworks_2d_radius     = nil,   -- Optional separate radius for 2D mode (nil = use fireworks_radius)
        fireworks_min_interval  = 0.3,   -- Min seconds between random firework spawns
        fireworks_max_interval  = 1.5,   -- Max seconds between random firework spawns
        fireworks_pitch_deg     = -85,   -- Base launch pitch in degrees (-90 = straight up)
        fireworks_pitch_var_deg = 10,    -- Random pitch spread (+/- degrees)
    },

    -- 6. Stage & animation timings (seconds)
    timings = {
        init_settle_sec     = 0.05, -- Brief settle to capture default menu camera
        cam_glide_sec       = 1.60, -- Smooth camera glide duration between CAMPOS targets
        exit_glide_sec      = 1.20, -- Smooth camera glide back to GUI 0 Main Menu when ceremony ends (0 = instant snap)
        cup_finished_sec    = 4.00, -- Stage 3 hold duration
        title_delay_sec     = 1.00, -- Delay after camera arrives before "3rd/2nd/1st place" appears
        name_delay_sec      = 1.00, -- Delay after rank title before racer name + car drop
        reveal_hold_sec     = 5.00, -- Hold after car drop (Stages 4-5) and after trophy stops (Stage 6)
        trophy_delay_sec    = 3.00, -- Stage 6 wait after 1st car drop before Cup trophy spawns
        podium_showcase_sec = 15.0, -- Stage 8 unobstructed full-podium showcase duration
        msg_step_sec        = 2.00, -- Stage 9 delay between message parts (Option 1)
        msg_hold_sec        = 15.0, -- Stage 10 completed messages hold duration
        cards_2d_hold_sec   = 8.00, -- Custom-frontend 2D Gold/Silver/Bronze cards hold duration
        skip_debounce_sec   = 0.28, -- Anti double-skip debounce for ENTER/FIRE & Esc
    },

    -- 8. Editable text templates (leave nil to use built-in English/Polski Locale defaults)
    text = {
        cup_finished    = nil, -- e.g. "%s Cup finished!"
        place_3rd       = nil, -- e.g. "3rd place"
        place_2nd       = nil, -- e.g. "2nd place"
        place_1st       = nil, -- e.g. "1st place"
        congrats        = nil, -- e.g. "Congratulations!"
        winner_line     = nil, -- e.g. "You are the winner!" (shown centered below Winner name)
        podium_humans   = nil, -- e.g. "Great podium finish!" (shown centered below 2nd/3rd human names)
        better_luck_sub = nil, -- e.g. "Better luck next time!" (shown centered below 4th+ human names)
        better_luck_all = nil, -- e.g. "Better luck next time!" (Option 2: CPU won)
        showcase_hint   = nil, -- e.g. "Press ENTER / FIRE to continue"
    },

    -- 9. Stages 4-6 Reveal UI (native big red 1st/2nd/3rd from gfx/font.bmo -> gfx/font.bmp + borderless larger name)
    reveal_ui = {
        use_font_bmp_gfx      = true,  -- Slice native 1st/2nd/3rd sprites from gfx/font.bmo (auto-falls back to gfx/font.bmp)
        prefer_font_bmo       = true,  -- Try high-res gfx/font.bmo first before gfx/font.bmp
        top_y                 = 24,    -- Top screen Y position of the big place graphic
        gfx_scale             = 4.5,   -- Pixel multiplier for 3rd & 2nd place sprites (+50% larger; same scale for digit & suffix)
        gfx_scale_1st         = 5.4,   -- Larger pixel multiplier for 1st place sprite (+50% larger)
        suffix_gap            = 6,     -- Horizontal gap (virtual px) between big digit and st/nd/rd suffix
        suffix_y_offset_ratio = 0.54,  -- Vertical alignment of st/nd/rd relative to digit height (0.0=top, ~0.54=bottom baseline)
        name_gap              = 52,    -- Vertical gap below bottom of place graphic to borderless racer name
        name_scale            = 1.55,  -- Borderless racer name scale for 3rd & 2nd place
        name_scale_1st        = 1.78,  -- Borderless racer name scale for 1st place
    },

    -- 10. Stages 9-10 Final Messages UI (borderless translucent strips, clustered around screen center, 2-line centered blocks)
    final_msg_ui = {
        center_y_ratio   = 0.45,  -- Vertical center anchor for Block 2 (Winner) as fraction of screen height
        block_gap        = 26,    -- Vertical gap (px) between sequential message blocks (Block 1 above, Blocks 3 & 4 below)
        inner_line_gap   = 8,     -- Vertical gap (px) between Line 1 (player name/names) and Line 2 (message text) inside a block
        scale_mult       = 1.0,   -- Master multiplier applied to all Stage 9-10 message font scales
        congrats_scale   = 1.72,  -- Block 1 ("Congratulations!") font scale
        winner_scale     = 1.42,  -- Block 2 (Winner name + "You are the winner!") font scale
        others_scale     = 1.18,  -- Blocks 3 & 4 (2nd/3rd podium humans, then 4th+ humans) font scale
        lose_names_scale = 1.35,  -- Option 2 (CPU won) Line 1 player list font scale
        lose_msg_scale   = 1.45,  -- Option 2 (CPU won) Line 2 "Better luck next time!" font scale
        bg_rgba          = { 10, 12, 20, 145 }, -- Borderless translucent background strip (matches bottom skip hint)
        bg_pad_x         = 28,    -- Horizontal padding around each message block
        bg_pad_y         = 12,    -- Vertical padding around each message block
    },
}

-- ################################################################################################################################ --
-- CONSTANTS & COMPATIBILITY WRAPPERS
-- ################################################################################################################################ --

local DATA_DIR          = "splitscreen_championship_data"
local POINT_SCHEMES_REL = "mods/" .. DATA_DIR .. "/point_schemes.txt"
local SAVE_VERSION      = 2

local KEY_BACKSPACE = 8
local KEY_RETURN    = 13
local KEY_ESCAPE    = 27
local KEY_SPACE     = 32
local KEY_MINUS     = 45
local KEY_0         = 48
local KEY_1         = 49
local KEY_2         = 50
local KEY_3         = 51
local KEY_4         = 52
local KEY_5         = 53
local KEY_6         = 54
local KEY_7         = 55
local KEY_8         = 56
local KEY_9         = 57
local KEY_EQUALS    = 61
local KEY_LBRACKET  = 91
local KEY_RBRACKET  = 93
local KEY_A         = 97
local KEY_C         = 99
local KEY_D         = 100
local KEY_E         = 101
local KEY_F         = 102
local KEY_G         = 103
local KEY_Q         = 113
local KEY_R         = 114
local KEY_S         = 115
local KEY_T         = 116
local KEY_V         = 118
local KEY_W         = 119
local KEY_F6        = 1073741887
local KEY_F7        = 1073741888
local KEY_F8        = 1073741889
local KEY_KP_MINUS  = 1073741910
local KEY_KP_PLUS   = 1073741911
local KEY_KP_ENTER  = 1073741912
local KEY_RIGHT     = 1073741903
local KEY_LEFT      = 1073741904
local KEY_DOWN      = 1073741905
local KEY_UP        = 1073741906
local KEY_LCTRL     = 1073742048
local KEY_LSHIFT    = 1073742049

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
        col_best           = "BEST",
        col_total          = "TOTAL",
        prompt_award       = "Press ENTER / FIRE to award points",
        prompt_tallying    = "Awarding points... (Press ENTER / FIRE to finish)",
        prompt_next_track  = "Press ENTER / FIRE for Next Track: %s",
        prompt_to_podium   = "Press ENTER / FIRE for Final Podium",
        loading_next_track = "NEXT TRACK: %s",
        loading_podium     = "PREPARING FINAL PODIUM...",
        podium_title       = "CHAMPIONSHIP COMPLETE!",
        podium_standings           = "FINAL CHAMPIONSHIP STANDINGS",
        podium_race_summary        = "ALL RACES SUMMARY",
        podium_standings_next_hint = "Press ENTER / FIRE for All Races Summary  |  ESC: Main Menu",
        summary_skip_cell          = "SKIP",
        summary_scroll_rows        = "UP/DOWN: Cars (%d-%d / %d)",
        summary_scroll_cols        = "LEFT/RIGHT: Tracks (%d-%d / %d)",
        podium_champion    = "CHAMPION: %s",
        podium_cup_done    = "%s Cup finished!",
        podium_place_3rd   = "3rd place",
        podium_place_2nd   = "2nd place",
        podium_place_1st   = "1st place",
        podium_congrats    = "Congratulations!",
        -- podium_winner_line = "You are the winner!",
        podium_winner_line = "Dojebales Zydem do pieca!",
        -- podium_other_med   = "Great podium finish!",
        podium_other_med   = "Postarales sie na mocne 30%!",
        -- podium_better_sub  = "Better luck next time!",
        podium_better_sub  = "Gorzej niz polska reprezentacja!",
        -- podium_better_all  = "Better luck next time!",
        podium_better_all  = "Zjebaliscie po calosci!",
        podium_skip_hint   = "Press ENTER / FIRE to continue",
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
        col_best           = "NAJL.",
        col_total          = "SUMA",
        prompt_award       = "Nacisnij ENTER / FIRE aby przyznac punkty",
        prompt_tallying    = "Naliczanie punktow... (ENTER / FIRE aby pominac)",
        prompt_next_track  = "Nacisnij ENTER / FIRE - Nastepny tor: %s",
        prompt_to_podium   = "Nacisnij ENTER / FIRE - Podium koncowe",
        loading_next_track = "NASTEPNY TOR: %s",
        loading_podium     = "PRZYGOTOWYWANIE PODIUM...",
        podium_title       = "MISTRZOSTWA ZAKONCZONE!",
        podium_standings           = "KONCOWA KLASYFIKACJA MISTRZOSTW",
        podium_race_summary        = "PODSUMOWANIE WSZYSTKICH WYSCIGOW",
        podium_standings_next_hint = "ENTER / FIRE: Podsumowanie wyscigow  |  ESC: Menu glowne",
        summary_skip_cell          = "POMIN.",
        summary_scroll_rows        = "GORA/DOL: Auta (%d-%d / %d)",
        summary_scroll_cols        = "LEWO/PRAWO: Tory (%d-%d / %d)",
        podium_champion    = "MISTRZ: %s",
        podium_cup_done    = "Puchar %s zakonczony!",
        podium_place_3rd   = "3. miejsce",
        podium_place_2nd   = "2. miejsce",
        podium_place_1st   = "1. miejsce",
        podium_congrats    = "Gratulacje!",
        -- podium_winner_line = "Zwyciestwo!",
        -- podium_other_med   = "Swietne miejsce na podium!",
        -- podium_better_sub  = "Powodzenia nastepnym razem!",
        -- podium_better_all  = "Powodzenia nastepnym razem!",
        podium_winner_line = "Dojebales Zydem do pieca!",
        podium_other_med   = "Postarales sie na mocne 30%!",
        podium_better_sub  = "Gorzej niz polska reprezentacja!",
        podium_better_all  = "Zjebaliscie po calosci!",
        --
        podium_skip_hint   = "Nacisnij ENTER / FIRE aby kontynuowac",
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
    -- Delete all remaining podium-spawned objects (Sparks=16, Fireworks=19, Cup=48) backwards to stay immune to index shifts
    if pb.initial_object_count ~= nil and ml.get_object_count and ml.get_object_type then
        local total = ml.get_object_count() or 0
        for oid = total - 1, pb.initial_object_count, -1 do
            local ot = ml.get_object_type(oid)
            if ot == 16 or ot == 19 or ot == 48 then
                ml.delete_object(oid)
            end
        end
    elseif pb.spawned_objects then
        for i = #pb.spawned_objects, 1, -1 do
            local obj_id = pb.spawned_objects[i]
            if obj_id ~= nil then
                ml.delete_object(obj_id)
            end
        end
    end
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
            if ml.set_car_velocity then ml.set_car_velocity(w.car_id, 0, 0, 0) end
            if w.yaw ~= nil then ml.set_car_angles(w.car_id, w.yaw, w.pitch, w.roll) end
            if w.controller ~= nil and ml.set_car_controller then
                ml.set_car_controller(w.car_id, w.controller)
            end
            if w.top_speed ~= nil and ml.set_car_top_speed then
                ml.set_car_top_speed(w.car_id, w.top_speed)
            end
            if w.steer_rate ~= nil and ml.set_car_steer_rate then
                ml.set_car_steer_rate(w.car_id, w.steer_rate)
            end
            if w.wheel_eng and ml.set_car_wheel_engine_ratio then
                for w_idx = 0, 3 do
                    if w.wheel_eng[w_idx] ~= nil then
                        ml.set_car_wheel_engine_ratio(w.car_id, w_idx, w.wheel_eng[w_idx])
                    end
                end
            end
        end
    end
    if pb.menu_cam then
        local mc = pb.menu_cam
        if mc.x ~= nil then ml.set_camera_pos(mc.x, mc.y, mc.z) end
        if mc.yaw ~= nil then ml.set_camera_angles(mc.yaw, mc.pitch or 0, mc.roll or 0) end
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
    stage_results       = {},   -- 2D table: [stage_idx][slot] = { place = rank|nil, points = number, skipped = boolean }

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
    podium_is_3d                    = false,
    podium_sorted                   = {},
    podium_cids                     = {},   -- { [1]=cid1st, [2]=cid2nd, [3]=cid3rd }
    podium_yaw                      = 0,
    podium_cam                      = nil,  -- { x, y, z, yaw, pitch, roll }
    podium_scroll_row               = 0,    -- 0-based top visible row for scrollable Stage 11 standings
    podium_scroll_visual            = 0,    -- smoothed pixel offset (Stage 11)
    podium_summary_scroll_row       = 0,    -- 0-based top visible row for Stage 12 race-by-race summary
    podium_summary_scroll_row_vis   = 0,    -- smoothed vertical pixel offset (Stage 12)
    podium_summary_scroll_col       = 0,    -- 0-based leftmost visible track column for Stage 12 summary
    podium_summary_scroll_col_vis   = 0,    -- smoothed horizontal pixel offset (Stage 12)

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

    if App.stage_results then
        for st_idx = 1, #App.stages do
            local st_map = App.stage_results[st_idx]
            if st_map then
                local parts = {}
                local any_skipped = false
                for _, r in ipairs(App.roster) do
                    local rec = st_map[r.slot]
                    if rec then
                        if rec.skipped then any_skipped = true end
                        parts[#parts + 1] = string.format("%d:%d:%d",
                            r.slot, rec.place or 0, rec.points or 0)
                    end
                end
                if #parts > 0 then
                    lines[#lines + 1] = string.format("stage_history=%d|%s|%s",
                        st_idx, tostring(any_skipped), table.concat(parts, ","))
                end
            end
        end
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
    local stage_results = {}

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
        elseif k == "stage_history" then
            local p = split_str(v, "|")
            local st_idx = tonumber(p[1])
            local is_skipped = (p[2] == "true")
            if st_idx and st_idx >= 1 and p[3] then
                stage_results[st_idx] = stage_results[st_idx] or {}
                for token in tostring(p[3]):gmatch("[^,]+") do
                    local s_str, pl_str, pt_str = token:match("^(%d+):(%d+):(%-?%d+)$")
                    local slot = tonumber(s_str)
                    local pl   = tonumber(pl_str)
                    local pts  = tonumber(pt_str) or 0
                    if slot then
                        stage_results[st_idx][slot] = {
                            place   = (pl and pl > 0 and not is_skipped) and pl or nil,
                            points  = pts,
                            skipped = is_skipped,
                        }
                    end
                end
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
        stage_results     = stage_results,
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
    App.stage_results     = saved.stage_results or {}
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
        -- Record skipped stage in 2D race history (+0 points to all)
        App.stage_results = App.stage_results or {}
        local st_rec = {}
        for _, entry in ipairs(App.roster) do
            st_rec[entry.slot] = { place = nil, points = 0, skipped = true }
        end
        App.stage_results[App.stage_index] = st_rec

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
    App.stage_results = App.stage_results or {}
    local st_rec = {}
    for _, row in ipairs(App.standings_rows) do
        row.display_points = row.base_points + row.awarded_points
        row.pending_points = 0
        row.entry.points   = row.display_points
        st_rec[row.entry.slot] = {
            place   = row.race_rank,
            points  = row.awarded_points or 0,
            skipped = false,
        }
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
    App.stage_results[App.stage_index] = st_rec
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
-- MODULE 7: PODIUM CEREMONY (STOCK 3D FINALE + CUSTOM-FRONTEND 2D CARDS + -DEV CALIBRATION)
-- See docs/PODIUM_SCENE.md for the complete specification.
-- ################################################################################################################################ --

local Podium = {
    rt = nil, -- Active ceremony runtime state
}

local DevCalib = {
    active          = false,
    cam_x           = -1260,
    cam_y           = -390,
    cam_z           = -780,
    cam_yaw         = 0,
    cam_pitch       = 0,
    test_cup_id     = nil,
    frozen_cars     = {}, -- [cid] = { x, y, z, yaw, pitch, roll }
    prev_gui        = -1,
    prev_ss         = nil,
    -- Object / Sparks / Fireworks Lab (-dev only)
    obj_type_id     = 16, -- Default: Spark Generator
    obj_use_context = true,
    obj_params      = { 0, 80, 40, 50 }, -- SparkGen: { particle_type, avg_speed, speed_var, frequency }
    obj_param_idx   = 1,  -- 1..4 = Flag1..4, 5 = Pitch(deg)
    obj_pitch_deg   = -85, -- Upward tilt (-Y is UP in RVGL)
    spawned_objs    = {}, -- { { id, type_id, name, x, y, z, yaw_deg, pitch_deg, roll_deg, context }, ... }
    live_spark      = nil, -- { id, x, y, z, yaw_deg, pitch_deg, roll_deg, context }
    salvo_active    = false,
    salvo_timer     = 0,
    salvo_step      = 0,
    cam_preset_idx  = 0,
}

local DEV_OBJECT_NAMES = {
    [0]  = "Spinning Barrel",     [1]  = "Beach Ball",          [2]  = "Planet",
    [3]  = "Toy Plane",           [4]  = "Toy Copter",          [5]  = "Dragon",
    [6]  = "Water",               [7]  = "Trolley",             [8]  = "Boat",
    [9]  = "Speed Pillars",       [10] = "Toy Radar",           [11] = "Toy Balloon",
    [12] = "Toy Horse",           [13] = "Toy Train",           [14] = "Strobe",
    [15] = "Football",            [16] = "Spark Generator",     [17] = "Space Man",
    [18] = "Shockwave (weapon)",  [19] = "Firework (weapon)",   [20] = "Bomb (weapon)",
    [21] = "Water Balloon (wpn)", [22] = "Zapper (weapon)",     [23] = "Small Oil (weapon)",
    [24] = "Oil (weapon)",        [25] = "Steel Ball (weapon)", [26] = "Unknown 26",
    [27] = "Turbo (weapon)",      [28] = "Unknown 28",          [29] = "Car Impact",
    [30] = "Pickup",              [31] = "Preview Model 31",    [32] = "Flappage",
    [33] = "Laser",               [34] = "Water Balloon Splash",[35] = "Bomb Aura",
    [36] = "Wobbly Cone",         [37] = "Probe Logo",          [38] = "Clouds",
    [39] = "Name Entry Wheel",    [40] = "Sprinkler",           [41] = "Sprinkler Hose",
    [42] = "Object Thrower",      [43] = "Basket Ball",         [44] = "Track Screen",
    [45] = "Clock",               [46] = "Carbox",              [47] = "Stream",
    [48] = "Cup",                 [49] = "3D Sound",            [50] = "Star",
    [51] = "Battle Tag Zapper",   [52] = "Tumbleweed",          [53] = "Small Screen",
    [54] = "Lantern",             [55] = "Skybox",              [56] = "Slider",
    [57] = "Bottle",              [58] = "Bucket",              [59] = "Traffic Cone",
    [60] = "Can",                 [61] = "Lilo",                [62] = "Star (weapon)",
    [63] = "Rain",                [64] = "Lightning",           [65] = "Ship Light",
    [66] = "Packet",              [67] = "ABC Block",           [68] = "Water Box",
    [69] = "Water Ripples",       [70] = "Gari Flag",           [71] = "Dolphin",
}

local DEV_VFX_FAVORITES = { 16, 19, 14, 50, 62, 18, 22, 27, 34, 35, 40, 47, 54, 63, 64, 65, 70, 11, 33, 37, 48 }

local DEV_PARTICLE_NAMES = {
    [0]  = "SPARK",        [1]  = "SPARK2",       [2]  = "SNOW",         [3]  = "POPCORN",
    [4]  = "GRAVEL",       [5]  = "SAND",         [6]  = "GRASS",        [7]  = "ELECTRIC",
    [8]  = "WATER",        [9]  = "DIRT",         [10] = "SMOKE1",       [11] = "SMOKE2",
    [12] = "SMOKE3",       [13] = "BLUE",         [14] = "BIGBLUE",      [15] = "SMALLORANGE",
    [16] = "SMALLRED",     [17] = "EXPLOSION1",   [18] = "EXPLOSION2",   [19] = "STAR",
    [20] = "PROBE_SMOKE",  [21] = "SPRINKLER",    [22] = "SPRINKLER_BIG",[23] = "DOLPHIN",
    [24] = "DOLPHIN_BIG",  [25] = "SPARK3",       [26] = "ROADDUST",     [27] = "GRASSDUST",
    [28] = "SOILDUST",     [29] = "GRAVELDUST",   [30] = "SANDDUST",
}

local function podium_text(cfg_key, locale_key, ...)
    local override = PODIUM_CONFIG.text and PODIUM_CONFIG.text[cfg_key]
    if type(override) == "string" and override ~= "" then
        if select("#", ...) > 0 then
            return string.format(override, ...)
        end
        return override
    end
    return Locale.t(locale_key, ...)
end

local function count_human_racers(sorted)
    local cnt = 0
    for _, entry in ipairs(sorted or {}) do
        if entry.is_human then cnt = cnt + 1 end
    end
    return cnt
end

local function format_podium_racer_name(entry, human_count, rank_hex)
    if not entry then return "" end
    local rhex = rank_hex or "{FFFFFF}"
    if entry.is_human then
        local pcol = PLAYER_COLORS[entry.player_id] or "{FFFFFF}"
        if (human_count or 2) >= 2 then
            return pcol .. "[P" .. tostring(entry.player_id) .. "] " .. entry.name .. "{FFFFFF}"
        end
        return pcol .. entry.name .. "{FFFFFF}"
    end
    return rhex .. entry.name .. "{FFFFFF}"
end

local function copy_vec3(v)
    return { v[1], v[2], v[3] }
end

local function lerp_vec3(a, b, t)
    return {
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
        a[3] + (b[3] - a[3]) * t,
    }
end

local function smoothstep(t)
    local c = clamp(t, 0, 1)
    return c * c * (3 - 2 * c)
end

local function eye_focus_to_pose(eye, focus)
    local dx = focus[1] - eye[1]
    local dy = focus[2] - eye[2]
    local dz = focus[3] - eye[3]
    local horiz = math.sqrt(dx * dx + dz * dz)
    local yaw = safe_atan2(dx, dz) + math.rad(PODIUM_CONFIG.camera.yaw_offset_deg or 0)
    local pitch = safe_atan2(dy, math.max(1e-4, horiz))
    if PODIUM_CONFIG.camera.invert_pitch then
        pitch = -pitch
    end
    return { x = eye[1], y = eye[2], z = eye[3], yaw = yaw, pitch = pitch, roll = 0 }
end

local function pose_to_eye_focus(x, y, z, yaw, pitch, dist)
    local d = dist or (PODIUM_CONFIG.camera.focus_log_distance or 500)
    local eff_yaw = yaw - math.rad(PODIUM_CONFIG.camera.yaw_offset_deg or 0)
    local eff_pitch = PODIUM_CONFIG.camera.invert_pitch and -pitch or pitch
    local cp = math.cos(eff_pitch)
    local fx = x + math.sin(eff_yaw) * cp * d
    local fy = y + math.sin(eff_pitch) * d
    local fz = z + math.cos(eff_yaw) * cp * d
    return { x, y, z }, { fx, fy, fz }
end

local function resolve_cup_trophy_variant()
    if PODIUM_CONFIG.trophy.variant_override ~= nil then
        return clamp(math.floor(PODIUM_CONFIG.trophy.variant_override), 0, 3)
    end
    local f = string.lower(App.cup_folder or "")
    local n = string.lower(App.cup_name or "")
    if f == "bronze" or n:find("bronze") then return 0 end
    if f == "silver" or n:find("silver") then return 1 end
    if f == "gold" or n:find("gold") then return 2 end
    if f == "platinum" or n:find("platinum") then return 3 end
    return 3 -- Custom cups default to Platinum
end

-- Two-mode podium resolution:
--   1) Default stock frontend ("levels/frontend", >= 3 frontend cars) -> Full 3D animated ceremony
--   2) Any other (custom) frontend                                     -> 2D Gold/Silver/Bronze podium cards
local function resolve_podium_scene(folder)
    local is_stock  = (string.lower(folder or "") == "frontend")
    local car_count = ml.get_car_count() or 0
    if not is_stock or car_count < 3 then
        log_info(string.format("Podium 2D cards active: level='%s' stock=%s car_count=%d",
            tostring(folder), tostring(is_stock), car_count))
        return false, {}, {}
    end

    local campos = {}
    for _, cname in ipairs({ "PODIUMSTART", "PODIUM", "PODIUMVIEW1", "PODIUMVIEW2", "PODIUMVIEW3" }) do
        local sc = PODIUM_CONFIG.stock_campos[cname]
        if sc then
            campos[cname] = { eye = copy_vec3(sc.eye), focus = copy_vec3(sc.focus) }
        end
    end

    local pedestals = {}
    for place = 1, 3 do
        local sp = PODIUM_CONFIG.stock_pedestals[place]
        pedestals[place] = {
            x     = sp.x,
            y     = sp.y,
            z     = sp.z,
            yaw   = math.rad(sp.yaw_deg or 0),
            pitch = math.rad(sp.pitch_deg or 0),
            roll  = math.rad(sp.roll_deg or 0),
        }
    end

    log_info(string.format("Podium 3D active: level='%s' (default stock frontend)", tostring(folder)))
    return true, campos, pedestals
end

local function track_podium_object(obj_id)
    if obj_id == nil then return nil end
    local pb = SettingsBackup.podium_backup
    if pb then
        pb.spawned_objects = pb.spawned_objects or {}
        pb.spawned_objects[#pb.spawned_objects + 1] = obj_id
    end
    return obj_id
end

local function podium_start_cam_glide(target_name, duration)
    local rt = Podium.rt
    if not rt or not rt.is_3d then return end
    local target = rt.campos[target_name]
    if not target then return end
    local dur = duration or PODIUM_CONFIG.timings.cam_glide_sec or 1.6
    rt.cam_anim = {
        from_eye   = copy_vec3(rt.cur_eye),
        from_focus = copy_vec3(rt.cur_focus),
        to_eye     = copy_vec3(target.eye),
        to_focus   = copy_vec3(target.focus),
        elapsed    = 0,
        duration   = math.max(0.01, dur),
        done       = false,
    }
end

local function podium_snap_cam(target_name)
    local rt = Podium.rt
    if not rt or not rt.is_3d then return end
    local target = rt.campos[target_name]
    if not target then return end
    rt.cur_eye   = copy_vec3(target.eye)
    rt.cur_focus = copy_vec3(target.focus)
    rt.cam_anim  = nil
    App.podium_cam = eye_focus_to_pose(rt.cur_eye, rt.cur_focus)
end

local function podium_get_car_spawn_pos(ped)
    return ped.x, ped.y + (PODIUM_CONFIG.car_drop.spawn_y_offset or 0), ped.z
end

local function podium_spawn_sparks(place, base_x, base_y, base_z, car_yaw)
    local rt = Podium.rt
    if not rt or not rt.is_3d or not PODIUM_CONFIG.vfx.enabled then return end
    if rt.sparks_stopped or rt.sparks_spawned[place] then return end
    rt.sparks_spawned[place] = true

    local vcfg = PODIUM_CONFIG.vfx
    local so = vcfg.sparks_offset or { x = 0, y = 0, z = 0 }
    local sa = vcfg.sparks_angles_deg or { yaw = 0, pitch = -90, roll = 0 }
    local spark_ctx = (vcfg.sparks_context_by_place and vcfg.sparks_context_by_place[place]) or vcfg.sparks_context
    local back_dist = vcfg.sparks_back_dist or 0
    local yaw = car_yaw or (rt.pedestals[place] and rt.pedestals[place].yaw) or 0
    local back_x = -math.sin(yaw) * back_dist
    local back_z = -math.cos(yaw) * back_dist
    local sx = base_x + back_x + (so.x or 0)
    local sy = base_y + (so.y or 0)
    local sz = base_z + back_z + (so.z or 0)
    local spark_id = ml.spawn_object(
        16,
        sx, sy, sz,
        math.rad(sa.yaw or 0), math.rad(sa.pitch or -90), math.rad(sa.roll or 0),
        spark_ctx
    )
    track_podium_object(spark_id)
    log_info(string.format("Spawned podium Sparks place=%d obj_id=%s pos=(%.1f, %.1f, %.1f) back=%.1f pitch=%.1f ctx=%s",
        place, tostring(spark_id), sx, sy, sz, back_dist, sa.pitch or 0,
        spark_ctx and ("{" .. table.concat(spark_ctx, ",") .. "}") or "nil"))
end

local function podium_stop_sparks()
    local rt = Podium.rt
    if not rt or rt.sparks_stopped then return end
    rt.sparks_stopped = true
    if not rt.is_3d then return end
    -- Delete all podium-spawned Spark Generators (type 16) backwards so Cup trophy (48) & native objects are untouched
    if ml.get_object_count and ml.get_object_type then
        local total = ml.get_object_count() or 0
        local start_idx = rt.initial_object_count or 0
        for oid = total - 1, start_idx, -1 do
            if ml.get_object_type(oid) == 16 then
                ml.delete_object(oid)
            end
        end
    end
end

local function podium_find_trophy_obj_id(rt)
    if not rt or not rt.trophy then return nil end
    local id = rt.trophy.obj_id
    if id ~= nil and ml.get_object_type and ml.get_object_type(id) == 48 then
        return id
    end
    if ml.get_object_count and ml.get_object_type then
        local total = ml.get_object_count() or 0
        local start_idx = rt.initial_object_count or 0
        for oid = total - 1, start_idx, -1 do
            if ml.get_object_type(oid) == 48 then
                rt.trophy.obj_id = oid
                return oid
            end
        end
    end
    return id
end

local function podium_next_firework_delay()
    local vcfg = PODIUM_CONFIG.vfx
    local lo = vcfg.fireworks_min_interval or 0.3
    local hi = vcfg.fireworks_max_interval or 1.5
    if hi < lo then lo, hi = hi, lo end
    return lo + math.random() * (hi - lo)
end

local function podium_spawn_one_firework()
    local rt = Podium.rt
    local vcfg = PODIUM_CONFIG.vfx
    if not rt or not vcfg.enabled or not vcfg.fireworks_enabled then return end

    local cx, cy, cz, radius
    if rt.is_3d then
        local fc = vcfg.fireworks_center
        if not fc then return end
        cx, cy, cz = fc[1], fc[2], fc[3]
        radius = math.max(0, vcfg.fireworks_radius or 200.0)
    else
        local cam_x, cam_y, cam_z = ml.get_camera_pos()
        local cam_yaw, cam_pitch  = ml.get_camera_angles()
        if not cam_x or not cam_yaw then
            local mr = rt.menu_raw
            if not mr or not mr.x then return end
            cam_x, cam_y, cam_z = mr.x, mr.y, mr.z
            cam_yaw, cam_pitch  = mr.yaw or 0, mr.pitch or 0
        end
        local dist = vcfg.fireworks_2d_cam_dist or 200.0
        local _, center = pose_to_eye_focus(cam_x, cam_y, cam_z, cam_yaw, cam_pitch or 0, dist)
        cx, cy, cz = center[1], center[2], center[3]
        radius = math.max(0, vcfg.fireworks_2d_radius or vcfg.fireworks_radius or 200.0)
    end

    -- Uniform random point inside a 3D sphere of radius R
    local u = math.random()
    local v = math.random()
    local theta = u * 2.0 * math.pi
    local phi   = math.acos(2.0 * v - 1.0)
    local r     = radius * (math.random() ^ (1.0 / 3.0))
    local sp    = math.sin(phi)
    local fx = cx + r * sp * math.cos(theta)
    local fy = cy + r * math.cos(phi)
    local fz = cz + r * sp * math.sin(theta)

    local yaw        = math.random() * 2.0 * math.pi
    local base_pitch = vcfg.fireworks_pitch_deg or -85
    local pitch_var  = vcfg.fireworks_pitch_var_deg or 10
    local pitch      = math.rad(base_pitch + (math.random() * 2.0 - 1.0) * pitch_var)

    ml.spawn_object(19, fx, fy, fz, yaw, pitch, 0)
end

local function podium_start_fireworks()
    local rt = Podium.rt
    local vcfg = PODIUM_CONFIG.vfx
    if not rt or rt.fireworks_active then return end
    if not vcfg.enabled or not vcfg.fireworks_enabled then return end
    rt.fireworks_active = true
    podium_spawn_one_firework()
    rt.fireworks_timer = podium_next_firework_delay()
end

local function podium_update_fireworks(dt)
    local rt = Podium.rt
    if not rt or not rt.fireworks_active then return end
    rt.fireworks_timer = (rt.fireworks_timer or 0) - dt
    if rt.fireworks_timer <= 0 then
        podium_spawn_one_firework()
        rt.fireworks_timer = podium_next_firework_delay()
    end
end

local function podium_spawn_pedestal_vfx(place)
    local rt = Podium.rt
    if not rt or not rt.is_3d or not PODIUM_CONFIG.vfx.enabled then return end
    if rt.vfx_spawned[place] then return end
    local ped = rt.pedestals[place]
    if not ped then return end
    rt.vfx_spawned[place] = true

    local vcfg = PODIUM_CONFIG.vfx
    if vcfg.sparks_on_land == false then
        local sx, sy, sz = podium_get_car_spawn_pos(ped)
        podium_spawn_sparks(place, sx, sy, sz, ped.yaw)
    end
end

local function podium_disable_wincar_ai(cid, silent)
    local ctrl_ok = false
    local cur_ctrl = nil
    if ml.set_car_controller then
        ctrl_ok = (ml.set_car_controller(cid, 0) == true)
        if ml.get_car_controller then
            cur_ctrl = ml.get_car_controller(cid)
        end
    end
    local ai_disabled = ctrl_ok and (cur_ctrl == nil or cur_ctrl == 0)
    if ai_disabled and ml.inject_car_input then
        ml.inject_car_input(cid, 0, 0, "NONE")
    end

    -- Belt-and-suspenders: also zero drive torque & steering so even if RVGL briefly ticks AI, the car cannot accelerate
    if ml.set_car_top_speed then ml.set_car_top_speed(cid, 0) end
    if ml.set_car_steer_rate then ml.set_car_steer_rate(cid, 0) end
    if ml.set_car_wheel_engine_ratio then
        for w_idx = 0, 3 do
            ml.set_car_wheel_engine_ratio(cid, w_idx, 0)
        end
    end

    if not silent then
        log_info(string.format("Podium wincar cid=%d AI disable: set_car_controller(0)=%s cur_ctrl=%s mode=%s",
            cid, tostring(ctrl_ok), tostring(cur_ctrl), ai_disabled and "static(0)+torque0" or "torque0-fallback"))
    end
    return ai_disabled
end

local function podium_reveal_car(place, snap_landed)
    local rt = Podium.rt
    if not rt or not rt.is_3d then return end
    local racer = App.podium_sorted[place]
    local ped   = rt.pedestals[place]
    local cid   = App.podium_cids[place]
    if not racer or not ped or cid == nil then return end

    local state = rt.cars[place]
    if not state then
        ml.set_car_model(cid, racer.model_id)
        ml.set_car_skin(cid, racer.skin_id or 0)
        ml.refresh_car(cid)
        ml.set_car_body_rendering_offset(cid, 0, 0, 0)
        local ai_disabled = podium_disable_wincar_ai(cid)
        local spawn_x, start_y, spawn_z = podium_get_car_spawn_pos(ped)
        state = {
            cid          = cid,
            ai_disabled  = ai_disabled,
            spawn_x      = spawn_x,
            spawn_y      = start_y,
            spawn_z      = spawn_z,
            prev_y       = start_y,
            drop_elapsed = 0,
            settled_time = 0,
            phys_settled = false,
            landed       = (snap_landed == true),
        }
        rt.cars[place] = state
        ml.set_car_pos(cid, spawn_x, start_y, spawn_z)
        if ml.set_car_velocity then ml.set_car_velocity(cid, 0, 0, 0) end
        ml.set_car_angles(cid, ped.yaw, ped.pitch, ped.roll)
    elseif snap_landed then
        -- Keep current live Y so skipping never teleports a falling/landed car back up into the air
        state.landed = true
    end
end

local function podium_spawn_trophy(snap_final)
    local rt = Podium.rt
    if not rt or not rt.is_3d or not PODIUM_CONFIG.trophy.enabled then return end
    local ped1 = rt.pedestals[1]
    if not ped1 then return end

    local cfg = PODIUM_CONFIG.trophy
    local end_x, end_y, end_z
    if cfg.absolute_pos then
        end_x, end_y, end_z = cfg.absolute_pos[1], cfg.absolute_pos[2], cfg.absolute_pos[3]
    else
        end_x, end_y, end_z = ped1.x + 65, ped1.y, ped1.z - 65
    end

    -- Aim trophy horizontally toward the PODIUM camera eye (with cfg.yaw_deg as optional fine-tune offset)
    local podium_cam = rt.campos and rt.campos.PODIUM
    local base_yaw
    if podium_cam and podium_cam.eye then
        base_yaw = safe_atan2(podium_cam.eye[1] - end_x, podium_cam.eye[3] - end_z)
    else
        base_yaw = ped1.yaw
    end
    local tyaw   = base_yaw + math.rad(cfg.yaw_deg or 0)
    local tpitch = math.rad(cfg.pitch_deg or 0)
    local troll  = math.rad(cfg.roll_deg or 0)

    if not rt.trophy then
        local start_y = snap_final and end_y or (end_y + (cfg.start_y_offset or -220))
        local variant = resolve_cup_trophy_variant()
        local obj_id = ml.spawn_object(48, end_x, start_y, end_z, tyaw, tpitch, troll, { variant })
        track_podium_object(obj_id)
        rt.trophy = {
            obj_id = obj_id,
            x      = end_x,
            cur_y  = start_y,
            end_y  = end_y,
            z      = end_z,
            yaw    = tyaw,
            pitch  = tpitch,
            roll   = troll,
            done   = (snap_final == true) or (obj_id == nil),
        }
        log_info(string.format("Spawned podium Cup object_id=%s variant=%d pos=(%.1f, %.1f->%.1f, %.1f) yaw=%.1f deg",
            tostring(obj_id), variant, end_x, start_y, end_y, end_z, math.deg(tyaw)))
    elseif snap_final then
        rt.trophy.cur_y = end_y
        rt.trophy.done  = true
        local tid = podium_find_trophy_obj_id(rt)
        if tid then
            ml.set_object_pos(tid, end_x, end_y, end_z)
            ml.set_object_angles(tid, tyaw, tpitch, troll)
        end
    end
end

local function podium_enter_phase(phase)
    local rt = Podium.rt
    if not rt then return end
    rt.phase       = phase
    rt.phase_timer = 0
    rt.reveal_sub  = nil

    if phase == "CAM_TO_START" then
        podium_start_cam_glide("PODIUMSTART", PODIUM_CONFIG.timings.cam_glide_sec)
    elseif phase == "CUP_FINISHED" then
        if rt.is_3d then podium_snap_cam("PODIUMSTART") end
    elseif phase == "FALLBACK_2D_CARDS" then
        podium_start_fireworks()
    elseif phase == "REVEAL_3RD" then
        rt.reveal_place = 3
        rt.reveal_sub   = "CAM_GLIDE"
        podium_start_cam_glide("PODIUMVIEW3", PODIUM_CONFIG.timings.cam_glide_sec)
    elseif phase == "REVEAL_2ND" then
        rt.reveal_place = 2
        rt.reveal_sub   = "CAM_GLIDE"
        podium_start_cam_glide("PODIUMVIEW2", PODIUM_CONFIG.timings.cam_glide_sec)
    elseif phase == "REVEAL_1ST" then
        rt.reveal_place = 1
        rt.reveal_sub   = "CAM_GLIDE"
        podium_start_cam_glide("PODIUMVIEW1", PODIUM_CONFIG.timings.cam_glide_sec)
    elseif phase == "CAM_TO_PODIUM" then
        podium_start_cam_glide("PODIUM", PODIUM_CONFIG.timings.cam_glide_sec)
    elseif phase == "PODIUM_SHOWCASE" then
        if rt.is_3d then podium_snap_cam("PODIUM") end
    elseif phase == "FINAL_MESSAGES" then
        if rt.is_3d then podium_snap_cam("PODIUM") end
        rt.msg_step = 1
        if (rt.msg_max_step or 1) <= 1 then
            rt.msg_step    = rt.msg_max_step or 1
            rt.phase       = "MESSAGES_HOLD"
            rt.phase_timer = 0
        end
    elseif phase == "MESSAGES_HOLD" then
        rt.msg_step = rt.msg_max_step
    elseif phase == "FINAL_STANDINGS" then
        if rt.is_3d then podium_snap_cam("PODIUM") end
        App.podium_scroll_row    = 0
        App.podium_scroll_visual = 0
    elseif phase == "FINAL_RACE_SUMMARY" then
        if rt.is_3d then podium_snap_cam("PODIUM") end
        App.podium_summary_scroll_row     = 0
        App.podium_summary_scroll_row_vis = 0
        App.podium_summary_scroll_col     = 0
        App.podium_summary_scroll_col_vis = 0
    end

    -- Stop celebratory fireworks & remove sparks once the last Stage 9 message appears (MESSAGES_HOLD) or on later stages
    if rt.phase == "MESSAGES_HOLD" or rt.phase == "FINAL_STANDINGS" or rt.phase == "FINAL_RACE_SUMMARY" or rt.phase == "EXIT_CAM_GLIDE" then
        rt.fireworks_active = false
        podium_stop_sparks()
    end
end

local function podium_first_reveal_phase()
    local n = #(App.podium_sorted or {})
    if n >= 3 then return "REVEAL_3RD" end
    if n >= 2 then return "REVEAL_2ND" end
    return "REVEAL_1ST"
end

local function podium_prepare_final_messages(sorted)
    local human_count = count_human_racers(sorted)
    local winner = sorted[1]
    local winner_is_human = (winner ~= nil and winner.is_human == true)

    local all_humans     = {}
    local podium_humans  = {} -- human player(s) finishing 2nd or 3rd (even if CPU won 1st)
    local rest_humans    = {} -- human player(s) finishing 4th+

    for rank, entry in ipairs(sorted) do
        if entry.is_human then
            local fname = format_podium_racer_name(entry, human_count)
            all_humans[#all_humans + 1] = fname
            if rank == 2 or rank == 3 then
                local ord = (rank == 2) and Locale.t("place_2nd") or Locale.t("place_3rd")
                podium_humans[#podium_humans + 1] = string.format("%s (%s)", fname, ord)
            elseif rank > 3 then
                rest_humans[#rest_humans + 1] = fname
            end
        end
    end

    local any_human_on_podium = winner_is_human or (#podium_humans > 0)
    local all_humans_str      = table.concat(all_humans, ", ")

    local msg_blocks = {}
    if any_human_on_podium then
        -- Block 1 (above center): "Congratulations!"
        msg_blocks[#msg_blocks + 1] = {
            kind  = "congrats",
            line1 = podium_text("congrats", "podium_congrats"),
            col1  = { 255, 220, 65 },
        }
        -- Winner block (if a human won 1st)
        if winner_is_human then
            local w_msg = podium_text("winner_line", "podium_winner_line")
            if w_msg:find("%%s") then w_msg = string.format(w_msg, "") end
            msg_blocks[#msg_blocks + 1] = {
                kind  = "winner",
                line1 = winner and format_podium_racer_name(winner, human_count) or "",
                line2 = w_msg,
                col1  = { 255, 255, 255 },
                col2  = { 255, 255, 255 },
            }
        end
        -- 2nd/3rd-place human player(s) block (shown whenever any human finishes 2nd or 3rd)
        if #podium_humans > 0 then
            local p_msg = podium_text("podium_humans", "podium_other_med")
            if p_msg:find("%%s") then p_msg = string.format(p_msg, "") end
            msg_blocks[#msg_blocks + 1] = {
                kind  = "podium_humans",
                line1 = table.concat(podium_humans, ", "),
                line2 = p_msg,
                col1  = { 255, 255, 255 },
                col2  = { 215, 235, 255 },
            }
        end
        -- 4th+ off-podium human player(s) block (shown when at least one human is on podium and others are 4th+)
        if #rest_humans > 0 then
            local r_msg = podium_text("better_luck_sub", "podium_better_sub")
            if r_msg:find("%%s") then r_msg = string.format(r_msg, "") end
            msg_blocks[#msg_blocks + 1] = {
                kind  = "rest_humans",
                line1 = table.concat(rest_humans, ", "),
                line2 = r_msg,
                col1  = { 255, 255, 255 },
                col2  = { 235, 210, 175 },
            }
        end
    else
        -- No human reached the podium (all human player(s) finished 4th+)
        -- 1 player only -> podium_better_sub; 2+ players -> podium_better_all
        local lose_msg
        if human_count <= 1 then
            lose_msg = podium_text("better_luck_sub", "podium_better_sub")
        else
            lose_msg = podium_text("better_luck_all", "podium_better_all")
        end
        if lose_msg:find("%%s") then lose_msg = string.format(lose_msg, "") end
        msg_blocks[1] = {
            kind  = (human_count <= 1) and "lose_solo" or "lose_all",
            line1 = all_humans_str,
            line2 = lose_msg,
            col1  = { 255, 255, 255 },
            col2  = { 255, 210, 120 },
        }
    end

    local msg_max_step = math.max(1, #msg_blocks)

    return {
        human_count         = human_count,
        winner_is_human     = winner_is_human,
        any_human_on_podium = any_human_on_podium,
        winner_name         = winner and format_podium_racer_name(winner, human_count) or "",
        all_humans_str      = all_humans_str,
        podium_str          = (#podium_humans > 0) and table.concat(podium_humans, ", ") or nil,
        rest_str            = (#rest_humans > 0) and table.concat(rest_humans, ", ") or nil,
        msg_blocks          = msg_blocks,
        msg_max_step        = msg_max_step,
    }
end

function Podium.begin(is_mock)
    if not is_mock then
        Persistence.clear()
    end

    -- Restore game settings but keep screensaver off during ceremony
    local prev_ss = SettingsBackup.saved_settings and SettingsBackup.saved_settings.screensaver
    if prev_ss == nil and ml.is_frontend_screensaver_enabled then
        prev_ss = ml.is_frontend_screensaver_enabled()
    end
    if not is_mock then
        SettingsBackup.restore_game_settings(true)
    end
    ml.enable_frontend_screensaver(false)

    -- Clean up any prior podium scene if re-triggered in -dev
    if SettingsBackup.podium_backup then
        SettingsBackup.restore_podium_scene()
        ml.enable_frontend_screensaver(false)
    end

    App.podium_sorted                 = RosterManager.sort_standings_copy(App.roster)
    App.podium_cids                   = { 0, 1, 2 }
    App.podium_cam                    = nil
    App.podium_scroll_row             = 0
    App.podium_scroll_visual          = 0
    App.podium_summary_scroll_row     = 0
    App.podium_summary_scroll_row_vis = 0
    App.podium_summary_scroll_col     = 0
    App.podium_summary_scroll_col_vis = 0
    App.state                         = "PODIUM_CEREMONY"
    App.input_unlock_time    = ml.time_now() + (PODIUM_CONFIG.timings.skip_debounce_sec or 0.28)

    if ml.get_gui() ~= -1 then
        ml.close_gui()
    end

    local folder = ml.get_current_level_folder() or ""
    local is_3d, campos, pedestals = resolve_podium_scene(folder)
    App.podium_is_3d = is_3d

    local msg_info = podium_prepare_final_messages(App.podium_sorted)

    local init_x, init_y, init_z = ml.get_camera_pos()
    local init_yaw, init_pitch, init_roll = ml.get_camera_angles()
    local init_eye, init_focus, menu_raw
    if init_x and init_yaw then
        init_eye, init_focus = pose_to_eye_focus(init_x, init_y, init_z, init_yaw, init_pitch or 0)
        menu_raw = { x = init_x, y = init_y, z = init_z, yaw = init_yaw, pitch = init_pitch or 0, roll = init_roll or 0 }
    elseif campos.PODIUMSTART then
        init_eye   = copy_vec3(campos.PODIUMSTART.eye)
        init_focus = copy_vec3(campos.PODIUMSTART.focus)
    else
        init_eye   = { 0, -250, 0 }
        init_focus = { 0, -250, 500 }
    end

    local wincars = nil
    if is_3d then
        wincars = {}
        for cid = 0, 2 do
            local x, y, z = ml.get_car_pos(cid)
            local yaw, pitch, roll = ml.get_car_angles(cid)
            local ox, oy, oz = ml.get_car_body_rendering_offset(cid)
            local wheel_eng = {}
            if ml.get_car_wheel_engine_ratio then
                for w_idx = 0, 3 do
                    wheel_eng[w_idx] = ml.get_car_wheel_engine_ratio(cid, w_idx)
                end
            end
            wincars[#wincars + 1] = {
                car_id     = cid,
                model_id   = ml.get_car_model(cid),
                skin_id    = ml.get_car_skin(cid),
                x = x, y = y, z = z,
                yaw = yaw, pitch = pitch, roll = roll,
                ox = ox, oy = oy, oz = oz,
                controller = ml.get_car_controller and ml.get_car_controller(cid) or nil,
                top_speed  = ml.get_car_top_speed and ml.get_car_top_speed(cid) or nil,
                steer_rate = ml.get_car_steer_rate and ml.get_car_steer_rate(cid) or nil,
                wheel_eng  = wheel_eng,
            }
            -- Immediately disable AI & hide all 3 wincars at Stage 1 so they coast to a dead stop before reveal
            podium_disable_wincar_ai(cid, false)
            ml.set_car_body_rendering_offset(cid, 0, 9999999, 0)
            if ml.set_car_velocity then ml.set_car_velocity(cid, 0, 0, 0) end
        end
    end

    local init_obj_count = (ml.get_object_count and ml.get_object_count()) or 0
    SettingsBackup.podium_backup = {
        wincars              = wincars,
        spawned_objects      = {},
        initial_object_count = init_obj_count,
        menu_cam             = is_3d and menu_raw or nil,
        prev_screensaver     = prev_ss,
    }

    Podium.rt = {
        is_3d                = is_3d,
        is_mock              = (is_mock == true),
        initial_object_count = init_obj_count,
        campos               = campos,
        pedestals            = pedestals,
        cur_eye              = init_eye,
        cur_focus            = init_focus,
        menu_eye             = copy_vec3(init_eye),
        menu_focus           = copy_vec3(init_focus),
        menu_raw             = menu_raw,
        cam_anim             = nil,
        phase                = "INIT_POSE",
        phase_timer          = 0,
        reveal_place         = nil,
        reveal_sub           = nil,
        cars                 = {}, -- [1..3] = { cid, spawn_x/y/z, prev_y, drop_elapsed, settled_time, phys_settled, landed }
        vfx_spawned          = {}, -- [1..3] = true
        sparks_spawned       = {}, -- [1..3] = true (spawned when car lands if sparks_on_land=true)
        sparks_stopped       = false,
        fireworks_active     = false,
        fireworks_timer      = 0,
        trophy          = nil,
        human_count         = msg_info.human_count,
        winner_is_human     = msg_info.winner_is_human,
        any_human_on_podium = msg_info.any_human_on_podium,
        winner_name         = msg_info.winner_name,
        all_humans_str  = msg_info.all_humans_str,
        podium_str      = msg_info.podium_str,
        rest_str        = msg_info.rest_str,
        msg_blocks      = msg_info.msg_blocks,
        msg_step        = 0,
        msg_max_step    = msg_info.msg_max_step,
    }

    if is_3d then
        App.podium_cam = eye_focus_to_pose(init_eye, init_focus)
    end
    log_info(string.format("Started 12-stage Podium Ceremony: is_3d=%s racers=%d humans=%d mock=%s",
        tostring(is_3d), #App.podium_sorted, msg_info.human_count, tostring(is_mock == true)))
end

local function podium_update_cars_and_trophy(dt)
    local rt = Podium.rt
    if not rt or not rt.is_3d then return end

    local max_drift      = PODIUM_CONFIG.car_drop.max_xz_drift or 15
    local lock_angles    = (PODIUM_CONFIG.car_drop.lock_angles == true)
    local settle_timeout = PODIUM_CONFIG.car_drop.settle_timeout_sec or 1.60

    for place = 1, 3 do
        local st  = rt.cars[place]
        local ped = rt.pedestals[place]
        if st and ped and not (DevCalib.active and DevCalib.frozen_cars[st.cid]) then
            -- Re-enforce static controller=0 if RVGL frontend ever resets wincar controller back to AI
            if ml.get_car_controller and ml.set_car_controller then
                local cur_ctrl = ml.get_car_controller(st.cid)
                if cur_ctrl ~= nil and cur_ctrl ~= 0 then
                    podium_disable_wincar_ai(st.cid, st.ctrl_reapplied_logged == true)
                    if not st.ctrl_reapplied_logged then
                        log_info(string.format("Podium wincar cid=%d controller reverted to %s; re-applied static(0).",
                            st.cid, tostring(cur_ctrl)))
                        st.ctrl_reapplied_logged = true
                    end
                    st.ai_disabled = true
                end
            end
            if st.ai_disabled and ml.inject_car_input then
                ml.inject_car_input(st.cid, 0, 0, "NONE")
            end

            local live_x, live_y, live_z = ml.get_car_pos(st.cid)
            local cur_y = live_y or st.prev_y or ped.y

            -- With AI disabled (controller=0), let RVGL native physics drop & rest the car flicker-free;
            -- only re-center X/Z if it actually drifts horizontally beyond max_xz_drift.
            if live_x and live_z then
                local dx = live_x - ped.x
                local dz = live_z - ped.z
                if (dx * dx + dz * dz) > (max_drift * max_drift) then
                    if not st.drift_logged then
                        local ctrl_now = ml.get_car_controller and ml.get_car_controller(st.cid) or -1
                        log_info(string.format("Podium drift guard fired on place=%d cid=%d: dx=%.1f dz=%.1f y=%.1f ctrl=%s",
                            place, st.cid, dx, dz, cur_y, tostring(ctrl_now)))
                        st.drift_logged = true
                    end
                    ml.set_car_pos(st.cid, ped.x, cur_y, ped.z)
                    if ml.get_car_velocity and ml.set_car_velocity then
                        local _, vy, _ = ml.get_car_velocity(st.cid)
                        ml.set_car_velocity(st.cid, 0, vy or 0, 0)
                    end
                    ml.set_car_angles(st.cid, ped.yaw, ped.pitch, ped.roll)
                elseif lock_angles then
                    ml.set_car_angles(st.cid, ped.yaw, ped.pitch, ped.roll)
                end
            end

            if not st.phys_settled then
                st.drop_elapsed = (st.drop_elapsed or 0) + dt
                if math.abs(cur_y - (st.prev_y or cur_y)) < 1.5 and st.drop_elapsed >= 0.25 then
                    st.settled_time = (st.settled_time or 0) + dt
                else
                    st.settled_time = 0
                end
                if st.settled_time >= 0.15 or st.drop_elapsed >= settle_timeout then
                    st.phys_settled = true
                    st.landed       = true
                    if PODIUM_CONFIG.vfx.sparks_on_land ~= false then
                        local live_yaw = ml.get_car_angles and select(1, ml.get_car_angles(st.cid)) or ped.yaw
                        podium_spawn_sparks(place, live_x or ped.x, cur_y, live_z or ped.z, live_yaw)
                    end
                end
            end
            st.prev_y = cur_y
        end
    end

    -- Trophy smooth vertical descent (Stage 6.8)
    local tr = rt.trophy
    if tr and not tr.done then
        local spd = PODIUM_CONFIG.trophy.drop_speed or 110
        tr.cur_y = tr.cur_y + spd * dt
        if tr.cur_y >= tr.end_y then
            tr.cur_y = tr.end_y
            tr.done  = true
        end
        local tid = podium_find_trophy_obj_id(rt)
        if tid then
            ml.set_object_pos(tid, tr.x, tr.cur_y, tr.z)
            ml.set_object_angles(tid, tr.yaw, tr.pitch, tr.roll)
        end
    end
end

local function podium_update_reveal_stage(dt, place, next_phase)
    local rt = Podium.rt
    local tm = PODIUM_CONFIG.timings

    if rt.reveal_sub == "CAM_GLIDE" then
        if not rt.cam_anim or rt.cam_anim.done then
            rt.reveal_sub  = "DELAY_TITLE"
            rt.phase_timer = 0
        end
    elseif rt.reveal_sub == "DELAY_TITLE" then
        rt.phase_timer = rt.phase_timer + dt
        if rt.phase_timer >= (tm.title_delay_sec or 1.0) then
            rt.reveal_sub  = "DELAY_NAME"
            rt.phase_timer = 0
            podium_start_fireworks()
            ml.play_2d_sound(SFX.NAV, 100)
        end
    elseif rt.reveal_sub == "DELAY_NAME" then
        rt.phase_timer = rt.phase_timer + dt
        if rt.phase_timer >= (tm.name_delay_sec or 1.0) then
            podium_reveal_car(place, false)
            podium_spawn_pedestal_vfx(place)
            if place == 1 then
                ml.play_2d_sound(SFX.FANFARE, 150)
                rt.reveal_sub  = "DELAY_TROPHY"
                rt.phase_timer = 0
            else
                ml.play_2d_sound(SFX.CONFIRM, 110, 44100)
                rt.reveal_sub  = "HOLD"
                rt.phase_timer = 0
            end
        end
    elseif rt.reveal_sub == "DELAY_TROPHY" then
        rt.phase_timer = rt.phase_timer + dt
        if rt.phase_timer >= (tm.trophy_delay_sec or 3.0) then
            if PODIUM_CONFIG.trophy.enabled then
                podium_spawn_trophy(false)
                rt.reveal_sub  = "TROPHY_DROP"
                rt.phase_timer = 0
            else
                rt.reveal_sub  = "HOLD"
                rt.phase_timer = 0
            end
        end
    elseif rt.reveal_sub == "TROPHY_DROP" then
        if not rt.trophy or rt.trophy.done then
            rt.reveal_sub  = "HOLD"
            rt.phase_timer = 0
        end
    elseif rt.reveal_sub == "HOLD" then
        rt.phase_timer = rt.phase_timer + dt
        if rt.phase_timer >= (tm.reveal_hold_sec or 5.0) then
            podium_enter_phase(next_phase)
        end
    end
end

function Podium.update(dt)
    local step_dt = math.min(dt or 0.016, 0.1)
    if ml.get_gui() == 0 then
        ml.close_gui()
    end

    local rt = Podium.rt
    if not rt then return end

    -- Always keep cars & trophy animated/locked
    podium_update_cars_and_trophy(step_dt)

    -- Update active camera glide
    if rt.is_3d and rt.cam_anim and not rt.cam_anim.done then
        local ca = rt.cam_anim
        ca.elapsed = ca.elapsed + step_dt
        local t = smoothstep(ca.elapsed / ca.duration)
        rt.cur_eye   = lerp_vec3(ca.from_eye, ca.to_eye, t)
        rt.cur_focus = lerp_vec3(ca.from_focus, ca.to_focus, t)
        App.podium_cam = eye_focus_to_pose(rt.cur_eye, rt.cur_focus)
        if ca.elapsed >= ca.duration then
            ca.done = true
        end
    end

    -- Apply camera every frame unless -dev Free-Cam currently owns it (and let INIT_POSE settle native menu camera first)
    if rt.is_3d and rt.phase ~= "INIT_POSE" and App.podium_cam and not DevCalib.active then
        local c = App.podium_cam
        ml.set_camera_pos(c.x, c.y, c.z)
        ml.set_camera_angles(c.yaw, c.pitch, c.roll)
    end

    -- Pause auto-stage timer & fireworks while user is calibrating in Free-Cam
    if DevCalib.active then return end

    podium_update_fireworks(step_dt)

    local tm = PODIUM_CONFIG.timings
    local p  = rt.phase

    if p == "INIT_POSE" then
        rt.phase_timer = rt.phase_timer + step_dt
        if rt.phase_timer >= (tm.init_settle_sec or 0.05) then
            if rt.is_3d then
                -- Re-capture settled native GUI 0 menu camera so intro starts & exit returns cleanly to exact menu pose
                local sx, sy, sz = ml.get_camera_pos()
                local syaw, spitch, sroll = ml.get_camera_angles()
                if sx and syaw then
                    rt.cur_eye, rt.cur_focus = pose_to_eye_focus(sx, sy, sz, syaw, spitch or 0)
                    rt.menu_eye   = copy_vec3(rt.cur_eye)
                    rt.menu_focus = copy_vec3(rt.cur_focus)
                    rt.menu_raw   = { x = sx, y = sy, z = sz, yaw = syaw, pitch = spitch or 0, roll = sroll or 0 }
                    if SettingsBackup.podium_backup then
                        SettingsBackup.podium_backup.menu_cam = rt.menu_raw
                    end
                    App.podium_cam = eye_focus_to_pose(rt.cur_eye, rt.cur_focus)
                end
                podium_enter_phase("CAM_TO_START")
            else
                ml.play_2d_sound(SFX.FANFARE, 150)
                podium_enter_phase("CUP_FINISHED")
            end
        end
    elseif p == "CAM_TO_START" then
        if not rt.cam_anim or rt.cam_anim.done then
            podium_enter_phase("CUP_FINISHED")
        end
    elseif p == "CUP_FINISHED" then
        rt.phase_timer = rt.phase_timer + step_dt
        if rt.phase_timer >= (tm.cup_finished_sec or 4.0) then
            if rt.is_3d then
                podium_enter_phase(podium_first_reveal_phase())
            else
                podium_enter_phase("FALLBACK_2D_CARDS")
            end
        end
    elseif p == "FALLBACK_2D_CARDS" then
        rt.phase_timer = rt.phase_timer + step_dt
        if rt.phase_timer >= (tm.cards_2d_hold_sec or 8.0) then
            podium_enter_phase("FINAL_MESSAGES")
        end
    elseif p == "REVEAL_3RD" then
        podium_update_reveal_stage(step_dt, 3, "REVEAL_2ND")
    elseif p == "REVEAL_2ND" then
        podium_update_reveal_stage(step_dt, 2, "REVEAL_1ST")
    elseif p == "REVEAL_1ST" then
        podium_update_reveal_stage(step_dt, 1, "CAM_TO_PODIUM")
    elseif p == "CAM_TO_PODIUM" then
        if not rt.cam_anim or rt.cam_anim.done then
            podium_enter_phase("PODIUM_SHOWCASE")
        end
    elseif p == "PODIUM_SHOWCASE" then
        rt.phase_timer = rt.phase_timer + step_dt
        if rt.phase_timer >= (tm.podium_showcase_sec or 30.0) then
            podium_enter_phase("FINAL_MESSAGES")
        end
    elseif p == "FINAL_MESSAGES" then
        rt.phase_timer = rt.phase_timer + step_dt
        if rt.phase_timer >= (tm.msg_step_sec or 2.0) then
            rt.phase_timer = 0
            rt.msg_step = rt.msg_step + 1
            ml.play_2d_sound(SFX.NAV, 90)
            if rt.msg_step >= rt.msg_max_step then
                podium_enter_phase("MESSAGES_HOLD")
            end
        end
    elseif p == "MESSAGES_HOLD" then
        rt.phase_timer = rt.phase_timer + step_dt
        if rt.phase_timer >= (tm.msg_hold_sec or 15.0) then
            podium_enter_phase("FINAL_STANDINGS")
        end
    elseif p == "EXIT_CAM_GLIDE" then
        if not rt.cam_anim or rt.cam_anim.done then
            Podium.exit_to_main_menu()
        end
    end
end

local function podium_begin_exit_to_menu()
    local rt = Podium.rt
    local dur = PODIUM_CONFIG.timings.exit_glide_sec or 1.20
    if rt and rt.is_3d and rt.menu_eye and rt.menu_focus and dur > 0.01 then
        rt.phase       = "EXIT_CAM_GLIDE"
        rt.phase_timer = 0
        rt.cam_anim    = {
            from_eye   = copy_vec3(rt.cur_eye),
            from_focus = copy_vec3(rt.cur_focus),
            to_eye     = copy_vec3(rt.menu_eye),
            to_focus   = copy_vec3(rt.menu_focus),
            elapsed    = 0,
            duration   = dur,
            done       = false,
        }
    else
        Podium.exit_to_main_menu()
    end
end

-- Two-step smart skip (ENTER / FIRE)
function Podium.handle_accept()
    local rt = Podium.rt
    if not rt then return end
    if ml.time_now() < App.input_unlock_time then return end
    App.input_unlock_time = ml.time_now() + (PODIUM_CONFIG.timings.skip_debounce_sec or 0.28)
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)

    local p = rt.phase
    if p == "INIT_POSE" then
        if rt.is_3d then
            podium_enter_phase("CAM_TO_START")
        else
            podium_enter_phase("CUP_FINISHED")
        end
    elseif p == "CAM_TO_START" then
        podium_snap_cam("PODIUMSTART")
        podium_enter_phase("CUP_FINISHED")
    elseif p == "CUP_FINISHED" then
        if rt.is_3d then
            podium_enter_phase(podium_first_reveal_phase())
        else
            podium_enter_phase("FALLBACK_2D_CARDS")
        end
    elseif p == "FALLBACK_2D_CARDS" then
        podium_enter_phase("FINAL_MESSAGES")
    elseif p == "REVEAL_3RD" or p == "REVEAL_2ND" or p == "REVEAL_1ST" then
        local place = (p == "REVEAL_3RD") and 3 or ((p == "REVEAL_2ND") and 2 or 1)
        local next_phase = (p == "REVEAL_3RD") and "REVEAL_2ND" or ((p == "REVEAL_2ND") and "REVEAL_1ST" or "CAM_TO_PODIUM")
        local car_st = rt.cars[place]
        local trophy_pending = (place == 1 and PODIUM_CONFIG.trophy.enabled and (not rt.trophy or not rt.trophy.done))

        -- 1st press completes current stage into its finished HOLD view; 2nd press advances
        if rt.reveal_sub ~= "HOLD" or (not car_st or not car_st.landed) or trophy_pending then
            podium_snap_cam("PODIUMVIEW" .. tostring(place))
            podium_start_fireworks()
            podium_reveal_car(place, true)
            podium_spawn_pedestal_vfx(place)
            if place == 1 then
                podium_spawn_trophy(true)
            end
            rt.reveal_sub  = "HOLD"
            rt.phase_timer = 0
        else
            podium_enter_phase(next_phase)
        end
    elseif p == "CAM_TO_PODIUM" then
        podium_snap_cam("PODIUM")
        podium_enter_phase("PODIUM_SHOWCASE")
    elseif p == "PODIUM_SHOWCASE" then
        podium_enter_phase("FINAL_MESSAGES")
    elseif p == "FINAL_MESSAGES" then
        -- 1st press reveals all message parts immediately into Stage 10 hold
        podium_enter_phase("MESSAGES_HOLD")
    elseif p == "MESSAGES_HOLD" then
        podium_enter_phase("FINAL_STANDINGS")
    elseif p == "FINAL_STANDINGS" then
        podium_enter_phase("FINAL_RACE_SUMMARY")
    elseif p == "FINAL_RACE_SUMMARY" then
        podium_begin_exit_to_menu()
    elseif p == "EXIT_CAM_GLIDE" then
        Podium.exit_to_main_menu()
    end
end

-- Esc / PAUSE during Stages 1-10: jump straight to Stage 11 (Final Standings) with full 3D podium finalized;
-- on Stage 11 or Stage 12: exit straight to Main Menu
function Podium.jump_to_final_standings()
    local rt = Podium.rt
    if not rt then return end
    if ml.time_now() < App.input_unlock_time then return end
    App.input_unlock_time = ml.time_now() + (PODIUM_CONFIG.timings.skip_debounce_sec or 0.28)
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)

    if rt.phase == "FINAL_STANDINGS" or rt.phase == "FINAL_RACE_SUMMARY" then
        podium_begin_exit_to_menu()
        return
    elseif rt.phase == "EXIT_CAM_GLIDE" then
        Podium.exit_to_main_menu()
        return
    end

    if rt.is_3d then
        local max_place = math.min(3, #(App.podium_sorted or {}))
        for place = max_place, 1, -1 do
            podium_reveal_car(place, true)
            podium_spawn_pedestal_vfx(place)
        end
        if PODIUM_CONFIG.trophy.enabled then
            podium_spawn_trophy(true)
        end
        podium_snap_cam("PODIUM")
    end
    podium_enter_phase("FINAL_STANDINGS")
end

function Podium.exit_to_main_menu()
    local was_mock = Podium.rt and Podium.rt.is_mock
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
    DevCalib.cleanup()
    SettingsBackup.restore_podium_scene()
    if not was_mock then
        SettingsBackup.restore_game_settings(false)
    end
    Podium.rt         = nil
    App.state         = "IDLE"
    App.podium_is_3d  = false
    App.podium_sorted = {}
    App.stage_results = {}
    App.podium_cam    = nil
    ml.open_gui(0)
end

-- -dev Calibration & Object/VFX Lab Helper (active ONLY when ml.is_dev_mode_enabled() == true)
local function dev_safe_delete_object(id, expected_type)
    if id == nil then return end
    if expected_type ~= nil and ml.get_object_type then
        local cur_type = ml.get_object_type(id)
        if cur_type ~= expected_type then return end
    end
    ml.delete_object(id)
end

local function dev_format_context(ctx)
    if not ctx then return "nil" end
    local parts = {}
    for i = 1, #ctx do
        parts[i] = tostring(ctx[i])
    end
    return "{ " .. table.concat(parts, ", ") .. " }"
end

local function dev_build_active_context(force_on)
    if not force_on and not DevCalib.obj_use_context then return nil end
    local p = DevCalib.obj_params
    return { p[1] or 0, p[2] or 0, p[3] or 0, p[4] or 0 }
end

local function dev_clear_live_spark()
    if DevCalib.live_spark then
        dev_safe_delete_object(DevCalib.live_spark.id, 16)
        DevCalib.live_spark = nil
    end
end

local function dev_respawn_live_spark_in_place()
    if not DevCalib.live_spark then return end
    local ls = DevCalib.live_spark
    dev_safe_delete_object(ls.id, 16)
    local ctx = dev_build_active_context(false)
    local pitch_deg = DevCalib.obj_pitch_deg or 0
    local obj_id = ml.spawn_object(
        16, ls.x, ls.y, ls.z,
        math.rad(ls.yaw_deg or 0), math.rad(pitch_deg), math.rad(ls.roll_deg or 0),
        ctx
    )
    ls.id        = obj_id
    ls.pitch_deg = pitch_deg
    ls.context   = ctx
end

function DevCalib.cleanup()
    DevCalib.frozen_cars  = {}
    DevCalib.salvo_active = false
    DevCalib.salvo_timer  = 0
    dev_clear_live_spark()
    for i = #DevCalib.spawned_objs, 1, -1 do
        local entry = DevCalib.spawned_objs[i]
        if entry then
            dev_safe_delete_object(entry.id, entry.type_id)
        end
    end
    DevCalib.spawned_objs = {}
    if DevCalib.test_cup_id ~= nil then
        dev_safe_delete_object(DevCalib.test_cup_id, 48)
        DevCalib.test_cup_id = nil
    end
    if DevCalib.active then
        DevCalib.active = false
        if DevCalib.prev_ss ~= nil then
            ml.enable_frontend_screensaver(DevCalib.prev_ss)
            DevCalib.prev_ss = nil
        end
    end
end

function DevCalib.log_snapshot(tag)
    local cx, cy, cz = ml.get_camera_pos()
    local cyaw, cpitch, croll = ml.get_camera_angles()
    if DevCalib.active then
        cx, cy, cz = DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z
        cyaw, cpitch, croll = DevCalib.cam_yaw, DevCalib.cam_pitch, 0
    end
    if not cx then
        log_info("[DEV-CALIB] Could not read camera pose.")
        return
    end
    local eye, focus = pose_to_eye_focus(cx, cy, cz, cyaw or 0, cpitch or 0)
    log_info("========== [DEV-CALIB SNAPSHOT: " .. tostring(tag or "F7") .. "] ==========")
    log_info(string.format("Camera raw: pos=(%.2f, %.2f, %.2f) deg=(yaw=%.2f, pitch=%.2f, roll=%.2f)",
        cx, cy, cz, math.deg(cyaw or 0), math.deg(cpitch or 0), math.deg(croll or 0)))
    log_info(string.format("PODIUM_CONFIG.stock_campos entry: { eye = { %.1f, %.1f, %.1f }, focus = { %.1f, %.1f, %.1f } },",
        eye[1], eye[2], eye[3], focus[1], focus[2], focus[3]))

    local car_count = ml.get_car_count() or 0
    for cid = 0, math.min(2, car_count - 1) do
        local fc = DevCalib.frozen_cars[cid]
        local px, py, pz, pyaw, ppitch, proll
        if fc then
            px, py, pz = fc.x, fc.y, fc.z
            pyaw, ppitch, proll = fc.yaw, fc.pitch, fc.roll
        else
            px, py, pz = ml.get_car_pos(cid)
            pyaw, ppitch, proll = ml.get_car_angles(cid)
        end
        log_info(string.format("Wincar cid=%d%s -> { x = %.1f, y = %.1f, z = %.1f, yaw_deg = %.1f, pitch_deg = %.1f, roll_deg = %.1f },",
            cid, fc and " [FROZEN]" or "", px or 0, py or 0, pz or 0, math.deg(pyaw or 0), math.deg(ppitch or 0), math.deg(proll or 0)))
    end
    if DevCalib.test_cup_id ~= nil then
        local tx, ty, tz = ml.get_object_pos(DevCalib.test_cup_id)
        log_info(string.format("Test Cup (obj 48) pos = { %.1f, %.1f, %.1f }", tx or 0, ty or 0, tz or 0))
    end
    local ped1 = PODIUM_CONFIG.stock_pedestals and PODIUM_CONFIG.stock_pedestals[1]
    if DevCalib.live_spark then
        local ls = DevCalib.live_spark
        local pname = (ls.context and DEV_PARTICLE_NAMES[ls.context[1]]) or "DEFAULT"
        log_info(string.format("Live Spark (obj 16, %s) -> pos = { %.1f, %.1f, %.1f }, angles_deg = { yaw = %.1f, pitch = %.1f, roll = %.1f }, context = %s",
            pname, ls.x, ls.y, ls.z, ls.yaw_deg or 0, ls.pitch_deg or 0, ls.roll_deg or 0, dev_format_context(ls.context)))
        if ped1 then
            log_info(string.format("  offset_from_1st = { x = %.1f, y = %.1f, z = %.1f }",
                ls.x - ped1.x, ls.y - ped1.y, ls.z - ped1.z))
        end
    end
    for idx, entry in ipairs(DevCalib.spawned_objs) do
        log_info(string.format("Test Obj #%d: type=%d (%s) id=%s pos = { %.1f, %.1f, %.1f }, angles_deg = { yaw = %.1f, pitch = %.1f, roll = %.1f }, context = %s",
            idx, entry.type_id, entry.name or "?", tostring(entry.id),
            entry.x, entry.y, entry.z, entry.yaw_deg or 0, entry.pitch_deg or 0, entry.roll_deg or 0,
            dev_format_context(entry.context)))
        if ped1 then
            log_info(string.format("  offset_from_1st = { x = %.1f, y = %.1f, z = %.1f }",
                entry.x - ped1.x, entry.y - ped1.y, entry.z - ped1.z))
        end
    end
    log_info("==============================================================")
    if ml.announce then
        ml.announce("{55FF77}Logged camera, wincars & test objects to modloader.log (F7)", 1.8)
    end
end

function DevCalib.cycle_object(dir, favorites_only)
    if favorites_only then
        local cur_idx = 1
        for i, tid in ipairs(DEV_VFX_FAVORITES) do
            if tid == DevCalib.obj_type_id then cur_idx = i; break end
        end
        local next_idx = ((cur_idx - 1 + dir) % #DEV_VFX_FAVORITES) + 1
        DevCalib.obj_type_id = DEV_VFX_FAVORITES[next_idx]
    else
        DevCalib.obj_type_id = (DevCalib.obj_type_id + dir) % 72
    end
    local name = DEV_OBJECT_NAMES[DevCalib.obj_type_id] or ("Object " .. tostring(DevCalib.obj_type_id))
    if ml.announce then
        ml.announce(string.format("{55CCFF}Object [%d]: %s", DevCalib.obj_type_id, name), 1.2)
    end
end

function DevCalib.select_param(idx)
    DevCalib.obj_param_idx = clamp(idx, 1, 5)
end

function DevCalib.toggle_context_enabled()
    DevCalib.obj_use_context = not DevCalib.obj_use_context
    if DevCalib.live_spark then
        dev_respawn_live_spark_in_place()
    end
    if ml.announce then
        ml.announce(DevCalib.obj_use_context and "{55FF77}Object Context: ON" or "{FFCC44}Object Context: OFF (nil)", 1.2)
    end
end

function DevCalib.adjust_active_param(delta, big_step)
    local idx = DevCalib.obj_param_idx or 1
    if idx == 5 then
        local step = big_step and 45 or 10
        DevCalib.obj_pitch_deg = clamp((DevCalib.obj_pitch_deg or 0) + delta * step, -90, 90)
    else
        local step = 1
        if DevCalib.obj_type_id == 16 then
            if idx == 1 then
                step = big_step and 5 or 1
            else
                step = big_step and 50 or 10
            end
        else
            step = big_step and 10 or 1
        end
        local cur = DevCalib.obj_params[idx] or 0
        local nxt = cur + delta * step
        if DevCalib.obj_type_id == 16 then
            if idx == 1 then
                nxt = nxt % 31 -- Wrap 0..30 default RVGL particles
            else
                nxt = clamp(nxt, 0, 200)
            end
        end
        DevCalib.obj_params[idx] = nxt
    end
    if DevCalib.live_spark then
        dev_respawn_live_spark_in_place()
    end
end

function DevCalib.spawn_selected_object()
    local _, focus = pose_to_eye_focus(DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z, DevCalib.cam_yaw, DevCalib.cam_pitch, 320)
    local tid       = DevCalib.obj_type_id
    local name      = DEV_OBJECT_NAMES[tid] or ("Object " .. tostring(tid))
    local yaw_deg   = math.deg(DevCalib.cam_yaw or 0)
    local pitch_deg = DevCalib.obj_pitch_deg or 0
    local ctx       = dev_build_active_context(false)
    local obj_id    = ml.spawn_object(tid, focus[1], focus[2], focus[3], math.rad(yaw_deg), math.rad(pitch_deg), 0, ctx)
    local entry = {
        id        = obj_id,
        type_id   = tid,
        name      = name,
        x         = focus[1],
        y         = focus[2],
        z         = focus[3],
        yaw_deg   = yaw_deg,
        pitch_deg = pitch_deg,
        roll_deg  = 0,
        context   = ctx,
    }
    if tid ~= 19 then -- Fireworks self-detonate; don't clutter persistent list with spent missiles
        DevCalib.spawned_objs[#DevCalib.spawned_objs + 1] = entry
    end
    log_info(string.format("[DEV-OBJ] Spawned [%d] %s -> obj_id=%s pos=(%.1f, %.1f, %.1f) deg=(%.1f, %.1f, 0) ctx=%s",
        tid, name, tostring(obj_id), focus[1], focus[2], focus[3], yaw_deg, pitch_deg, dev_format_context(ctx)))
    if ml.announce then
        if obj_id ~= nil then
            ml.announce(string.format("{55FF77}Spawned [%d] %s (id=%d, ctx=%s)", tid, name, obj_id, dev_format_context(ctx)), 1.4)
        else
            ml.announce(string.format("{FF6666}Spawn [%d] %s returned nil (may not be supported here)", tid, name), 1.6)
        end
    end
end

function DevCalib.toggle_or_move_live_spark(remove_only)
    if remove_only and DevCalib.live_spark then
        dev_clear_live_spark()
        if ml.announce then ml.announce("{FFCC44}Removed Live Spark Generator", 1.2) end
        return
    end
    -- Switch editor to Spark Generator (16) so 4..8 & -/= show particle labels immediately
    DevCalib.obj_type_id = 16
    local _, focus = pose_to_eye_focus(DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z, DevCalib.cam_yaw, DevCalib.cam_pitch, 320)
    local yaw_deg   = math.deg(DevCalib.cam_yaw or 0)
    local pitch_deg = DevCalib.obj_pitch_deg or -85
    local ctx       = dev_build_active_context(false)
    dev_clear_live_spark()
    local obj_id = ml.spawn_object(16, focus[1], focus[2], focus[3], math.rad(yaw_deg), math.rad(pitch_deg), 0, ctx)
    DevCalib.live_spark = {
        id        = obj_id,
        x         = focus[1],
        y         = focus[2],
        z         = focus[3],
        yaw_deg   = yaw_deg,
        pitch_deg = pitch_deg,
        roll_deg  = 0,
        context   = ctx,
    }
    local pname = (ctx and DEV_PARTICLE_NAMES[ctx[1]]) or "DEFAULT"
    log_info(string.format("[DEV-OBJ] Live Spark (16) -> id=%s (%s) pos=(%.1f, %.1f, %.1f) pitch=%.1f ctx=%s",
        tostring(obj_id), pname, focus[1], focus[2], focus[3], pitch_deg, dev_format_context(ctx)))
    if ml.announce then
        ml.announce(string.format("{55FF77}Live Spark placed (%s, ctx=%s) - use 4..8 & -/= to tune live!", pname, dev_format_context(ctx)), 2.0)
    end
end

function DevCalib.launch_firework(use_cam_aim)
    local _, focus = pose_to_eye_focus(DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z, DevCalib.cam_yaw, DevCalib.cam_pitch, 320)
    local yaw   = DevCalib.cam_yaw or 0
    local pitch = use_cam_aim and (DevCalib.cam_pitch or 0) or math.rad(DevCalib.obj_pitch_deg or -85)
    local obj_id = ml.spawn_object(19, focus[1], focus[2], focus[3], yaw, pitch, 0)
    log_info(string.format("[DEV-OBJ] Fired Firework (19) -> id=%s pos=(%.1f, %.1f, %.1f) deg=(yaw=%.1f, pitch=%.1f)",
        tostring(obj_id), focus[1], focus[2], focus[3], math.deg(yaw), math.deg(pitch)))
    if ml.announce then
        ml.announce(string.format("{FFCC44}Firework launched! (pitch=%.0f deg, Shift+F=cam aim)", math.deg(pitch)), 1.1)
    end
end

function DevCalib.fire_salvo_shot()
    local peds = (Podium.rt and Podium.rt.pedestals) or PODIUM_CONFIG.stock_pedestals
    if not peds or not peds[1] then return end
    local p1 = peds[1]
    local p2 = peds[2] or p1
    local p3 = peds[3] or p1
    -- 5 launch pads safely behind/flanking the podium line (away from PODIUM eye toward -X, +Z)
    local pads = {
        { x = p2.x - 130, y = p2.y - 10, z = p2.z + 130, yaw_off = -0.25 },
        { x = p1.x - 160, y = p1.y - 20, z = p1.z + 150, yaw_off = -0.10 },
        { x = p1.x - 180, y = p1.y - 30, z = p1.z + 180, yaw_off =  0.00 },
        { x = p1.x - 150, y = p1.y - 20, z = p1.z + 200, yaw_off =  0.10 },
        { x = p3.x - 130, y = p3.y - 10, z = p3.z + 130, yaw_off =  0.25 },
    }
    DevCalib.salvo_step = (DevCalib.salvo_step % #pads) + 1
    local pad = pads[DevCalib.salvo_step]
    local jitter_x = (math.random() - 0.5) * 40
    local jitter_z = (math.random() - 0.5) * 40
    local pitch = math.rad(DevCalib.obj_pitch_deg or -85)
    local yaw   = math.rad(170.7) + pad.yaw_off + (math.random() - 0.5) * 0.35
    ml.spawn_object(19, pad.x + jitter_x, pad.y, pad.z + jitter_z, yaw, pitch, 0)
end

function DevCalib.toggle_firework_salvo()
    DevCalib.salvo_active = not DevCalib.salvo_active
    DevCalib.salvo_timer  = 0
    if DevCalib.salvo_active then
        DevCalib.fire_salvo_shot()
        if ml.announce then
            ml.announce("{55FF77}Podium Fireworks Salvo ON (8 + -/= adjusts launch pitch, G to stop)", 2.0)
        end
    else
        if ml.announce then
            ml.announce("{FFCC44}Podium Fireworks Salvo OFF", 1.2)
        end
    end
end

function DevCalib.snap_to_podium_cam(cycle_all)
    local order = { "PODIUM", "PODIUMVIEW1", "PODIUMVIEW2", "PODIUMVIEW3", "PODIUMSTART" }
    local cname
    if cycle_all then
        DevCalib.cam_preset_idx = (DevCalib.cam_preset_idx % #order) + 1
        cname = order[DevCalib.cam_preset_idx]
    else
        DevCalib.cam_preset_idx = 1
        cname = "PODIUM"
    end
    local target = (Podium.rt and Podium.rt.campos and Podium.rt.campos[cname]) or PODIUM_CONFIG.stock_campos[cname]
    if not target then return end
    local pose = eye_focus_to_pose(target.eye, target.focus)
    DevCalib.cam_x     = pose.x
    DevCalib.cam_y     = pose.y
    DevCalib.cam_z     = pose.z
    DevCalib.cam_yaw   = pose.yaw
    DevCalib.cam_pitch = pose.pitch
    if ml.announce then
        ml.announce("{55CCFF}Snapped Free-Cam to " .. cname, 1.2)
    end
end

function DevCalib.undo_last_object()
    local n = #DevCalib.spawned_objs
    if n == 0 then
        if DevCalib.live_spark then
            dev_clear_live_spark()
            if ml.announce then ml.announce("{FFCC44}Removed Live Spark", 1.1) end
        end
        return
    end
    local entry = table.remove(DevCalib.spawned_objs, n)
    if entry then
        dev_safe_delete_object(entry.id, entry.type_id)
        if ml.announce then
            ml.announce(string.format("{FFCC44}Removed [%d] %s (%d remaining)", entry.type_id, entry.name or "?", #DevCalib.spawned_objs), 1.2)
        end
    end
end

function DevCalib.clear_all_objects()
    DevCalib.salvo_active = false
    dev_clear_live_spark()
    local count = #DevCalib.spawned_objs
    for i = count, 1, -1 do
        local entry = DevCalib.spawned_objs[i]
        if entry then dev_safe_delete_object(entry.id, entry.type_id) end
    end
    DevCalib.spawned_objs = {}
    if ml.announce then
        ml.announce(string.format("{FFCC44}Cleared all test objects (%d) & Live Spark / Salvo", count), 1.4)
    end
end

function DevCalib.toggle_freecam()
    if DevCalib.active then
        DevCalib.cleanup()
        if App.state == "IDLE" and DevCalib.prev_gui and DevCalib.prev_gui >= 0 then
            ml.open_gui(DevCalib.prev_gui)
        end
        if ml.announce then ml.announce("{FFCC44}DEV Free-Cam OFF", 1.2) end
        return
    end
    local cx, cy, cz = ml.get_camera_pos()
    local cyaw, cpitch = ml.get_camera_angles()
    DevCalib.cam_x     = cx or -1260
    DevCalib.cam_y     = cy or -390
    DevCalib.cam_z     = cz or -780
    DevCalib.cam_yaw   = cyaw or 0
    DevCalib.cam_pitch = cpitch or 0
    DevCalib.prev_gui  = ml.get_gui() or 0
    DevCalib.prev_ss   = ml.is_frontend_screensaver_enabled and ml.is_frontend_screensaver_enabled() or nil
    DevCalib.active    = true
    ml.enable_frontend_screensaver(false)
    if ml.get_gui() ~= -1 then ml.close_gui() end
    if ml.announce then
        ml.announce("{55CCFF}DEV Free-Cam + Object Lab ON: WASD+QE | V=Spark | F/G=Fireworks | [/]+SPACE=Obj | R=PodiumCam | F7=Log | F6=Exit", 3.5)
    end
end

function DevCalib.place_wincar_at_focus(cid)
    if (ml.get_car_count() or 0) <= cid then return end
    local _, focus = pose_to_eye_focus(DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z, DevCalib.cam_yaw, DevCalib.cam_pitch, 320)
    local face_yaw = safe_atan2(DevCalib.cam_x - focus[1], DevCalib.cam_z - focus[3])
    DevCalib.frozen_cars[cid] = {
        x     = focus[1],
        y     = focus[2],
        z     = focus[3],
        yaw   = face_yaw,
        pitch = 0,
        roll  = 0,
    }
    ml.set_car_body_rendering_offset(cid, 0, 0, 0)
    ml.set_car_pos(cid, focus[1], focus[2], focus[3])
    if ml.set_car_velocity then ml.set_car_velocity(cid, 0, 0, 0) end
    ml.set_car_angles(cid, face_yaw, 0, 0)
    log_info(string.format("[DEV-CALIB] Placed & froze wincar %d at (%.1f, %.1f, %.1f) yaw=%.1f deg",
        cid, focus[1], focus[2], focus[3], math.deg(face_yaw)))
    if ml.announce then
        ml.announce(string.format("{55FF77}Wincar %d placed & frozen (0 to unfreeze)", cid + 1), 1.4)
    end
end

function DevCalib.unfreeze_all_cars()
    DevCalib.frozen_cars = {}
    if ml.announce then ml.announce("{FFCC44}Unfroze all DEV wincars", 1.2) end
end

function DevCalib.toggle_test_cup()
    if DevCalib.test_cup_id ~= nil then
        ml.delete_object(DevCalib.test_cup_id)
        DevCalib.test_cup_id = nil
        if ml.announce then ml.announce("{FFCC44}Removed test Cup (obj 48)", 1.2) end
        return
    end
    local _, focus = pose_to_eye_focus(DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z, DevCalib.cam_yaw, DevCalib.cam_pitch, 280)
    local face_yaw = safe_atan2(DevCalib.cam_x - focus[1], DevCalib.cam_z - focus[3])
    local variant = PODIUM_CONFIG.trophy.variant_override or 3
    DevCalib.test_cup_id = ml.spawn_object(48, focus[1], focus[2], focus[3], face_yaw, 0, 0, { variant })
    log_info(string.format("[DEV-CALIB] Spawned test Cup obj_id=%s variant=%d at (%.1f, %.1f, %.1f)",
        tostring(DevCalib.test_cup_id), variant, focus[1], focus[2], focus[3]))
    if ml.announce then ml.announce("{55FF77}Spawned test Cup variant=" .. tostring(variant), 1.5) end
end

function DevCalib.start_mock_podium(cpu_wins)
    DevCalib.cleanup()
    local total_models = math.max(1, ml.get_total_car_models_count() or 8)
    local function safe_mid(m) return m % total_models end

    App.cup_name     = "Platinum"
    App.cup_folder   = "platinum"

    -- Collect up to 10 real installed race tracks so Stage 12 previews real gfx thumbnails & horizontal scrolling
    local mock_stages = {}
    local total_levels = ml.get_total_levels_count and ml.get_total_levels_count() or 0
    for lid = 0, total_levels - 1 do
        local ltype = ml.get_level_type and ml.get_level_type(lid) or 0
        local lfolder = ml.get_level_folder and ml.get_level_folder(lid) or ""
        local lname = ml.get_level_name and ml.get_level_name(lid) or ("Track " .. tostring(lid + 1))
        if ltype == 0 and lfolder ~= "" and string.lower(lfolder) ~= "frontend" then
            mock_stages[#mock_stages + 1] = {
                level_id = lid,
                name     = lname,
                folder   = lfolder,
                laps     = 3,
                mirrored = false,
                reversed = false,
            }
            if #mock_stages >= 10 then break end
        end
    end
    if #mock_stages == 0 then
        for i = 1, 10 do
            mock_stages[i] = { level_id = i - 1, name = "Mock Track " .. tostring(i), folder = "nhood1", laps = 3, mirrored = false, reversed = false }
        end
    end
    App.stages = mock_stages

    -- Ordered mock roster (index 1 = 1st overall ... index 8 = 8th overall)
    local mock_roster
    if cpu_wins then
        App.player_count = 2
        mock_roster = {
            { slot = 3, car_id = 2, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(2)) or "CPU Leader", model_id = safe_mid(2), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 1, car_id = 0, is_human = true,  player_id = 1, name = "Player 1",                                              model_id = safe_mid(0), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 4, car_id = 3, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(3)) or "CPU Three",  model_id = safe_mid(3), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 2, car_id = 1, is_human = true,  player_id = 2, name = "Player 2",                                              model_id = safe_mid(1), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 5, car_id = 4, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(4)) or "CPU Five",   model_id = safe_mid(4), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 6, car_id = 5, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(5)) or "CPU Six",    model_id = safe_mid(5), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 7, car_id = 6, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(6)) or "CPU Seven",  model_id = safe_mid(6), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 8, car_id = 7, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(7)) or "CPU Eight",  model_id = safe_mid(7), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
        }
    else
        -- 3-player mock (P1 1st, P2 2nd on podium, P3 4th off podium) so F8 exercises all 4 sequential Stage 9 message blocks
        App.player_count = 3
        mock_roster = {
            { slot = 1, car_id = 0, is_human = true,  player_id = 1, name = "Player 1",                                              model_id = safe_mid(0), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 2, car_id = 1, is_human = true,  player_id = 2, name = "Player 2",                                              model_id = safe_mid(1), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 4, car_id = 3, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(3)) or "CPU Three",  model_id = safe_mid(3), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 3, car_id = 2, is_human = true,  player_id = 3, name = "Player 3",                                              model_id = safe_mid(2), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 5, car_id = 4, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(4)) or "CPU Five",   model_id = safe_mid(4), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 6, car_id = 5, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(5)) or "CPU Six",    model_id = safe_mid(5), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 7, car_id = 6, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(6)) or "CPU Seven",  model_id = safe_mid(6), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
            { slot = 8, car_id = 7, is_human = false, player_id = 0, name = ml.get_car_name_from_model(safe_mid(7)) or "CPU Eight",  model_id = safe_mid(7), skin_id = 0, points = 0, wins = 0, best_place = 99, last_place = 99 },
        }
    end

    -- Build consistent 2D stage_results (6 scoring places + 2 zero-point places + 1 skipped stage) so totals match exactly
    local mock_pts = { 10, 6, 4, 3, 2, 1, 0, 0 }
    local stage_orders = {
        { 1, 2, 3, 4, 5, 6, 7, 8 },
        { 2, 1, 3, 4, 6, 5, 8, 7 },
        { 1, 3, 2, 5, 4, 6, 7, 8 },
        { 1, 2, 4, 3, 5, 7, 6, 8 },
        { 2, 1, 3, 4, 5, 6, 8, 7 },
        { 1, 2, 3, 4, 6, 5, 7, 8 },
        { 1, 3, 2, 4, 5, 6, 7, 8 },
        { 2, 1, 4, 3, 5, 6, 8, 7 },
        nil, -- Stage 9 mocked as skipped so Stage 12 exercises SKIP cells too
        { 1, 2, 3, 4, 5, 6, 7, 8 },
    }
    App.stage_results = {}
    for s = 1, #mock_stages do
        local st_map = {}
        local ord = stage_orders[s]
        if not ord then
            for _, entry in ipairs(mock_roster) do
                st_map[entry.slot] = { place = nil, points = 0, skipped = true }
            end
        else
            for place, roster_idx in ipairs(ord) do
                local entry = mock_roster[roster_idx]
                if entry then
                    local pts = mock_pts[place] or 0
                    st_map[entry.slot] = { place = place, points = pts, skipped = false }
                    entry.points = entry.points + pts
                    entry.last_place = place
                    if place < entry.best_place then entry.best_place = place end
                    if place == 1 then entry.wins = entry.wins + 1 end
                end
            end
        end
        App.stage_results[s] = st_map
    end

    App.roster = mock_roster
    Podium.begin(true)
    if ml.announce then
        ml.announce(cpu_wins and "{FFCC44}DEV Mock Podium (CPU Winner)" or "{55FF77}DEV Mock Podium (Human Winner)", 1.8)
    end
end

function DevCalib.update(dt)
    if not DevCalib.active then return end
    local step_dt = math.min(dt or 0.016, 0.1)
    if ml.get_gui() ~= -1 then ml.close_gui() end

    local mult = 1.0
    if ml.is_key_down(KEY_LSHIFT) then mult = 3.0 end
    if ml.is_key_down(KEY_LCTRL)  then mult = 0.25 end

    local rot_spd  = 1.4 * mult * step_dt
    local move_spd = 420.0 * mult * step_dt

    if ml.is_key_down(KEY_LEFT)  then DevCalib.cam_yaw   = DevCalib.cam_yaw - rot_spd end
    if ml.is_key_down(KEY_RIGHT) then DevCalib.cam_yaw   = DevCalib.cam_yaw + rot_spd end
    if ml.is_key_down(KEY_UP)    then DevCalib.cam_pitch = clamp(DevCalib.cam_pitch - rot_spd, -1.45, 1.45) end
    if ml.is_key_down(KEY_DOWN)  then DevCalib.cam_pitch = clamp(DevCalib.cam_pitch + rot_spd, -1.45, 1.45) end

    local fwd_x = math.sin(DevCalib.cam_yaw)
    local fwd_z = math.cos(DevCalib.cam_yaw)
    local rgt_x = math.cos(DevCalib.cam_yaw)
    local rgt_z = -math.sin(DevCalib.cam_yaw)

    if ml.is_key_down(KEY_W) then
        DevCalib.cam_x = DevCalib.cam_x + fwd_x * move_spd
        DevCalib.cam_z = DevCalib.cam_z + fwd_z * move_spd
    end
    if ml.is_key_down(KEY_S) then
        DevCalib.cam_x = DevCalib.cam_x - fwd_x * move_spd
        DevCalib.cam_z = DevCalib.cam_z - fwd_z * move_spd
    end
    if ml.is_key_down(KEY_D) then
        DevCalib.cam_x = DevCalib.cam_x + rgt_x * move_spd
        DevCalib.cam_z = DevCalib.cam_z + rgt_z * move_spd
    end
    if ml.is_key_down(KEY_A) then
        DevCalib.cam_x = DevCalib.cam_x - rgt_x * move_spd
        DevCalib.cam_z = DevCalib.cam_z - rgt_z * move_spd
    end
    if ml.is_key_down(KEY_E) then
        DevCalib.cam_y = DevCalib.cam_y - move_spd -- -Y is UP in RVGL
    end
    if ml.is_key_down(KEY_Q) then
        DevCalib.cam_y = DevCalib.cam_y + move_spd
    end

    -- Keep any 1/2/3-placed wincars frozen in place every frame so frontend AI cannot drive them away
    for cid, fc in pairs(DevCalib.frozen_cars) do
        ml.set_car_pos(cid, fc.x, fc.y, fc.z)
        if ml.set_car_velocity then ml.set_car_velocity(cid, 0, 0, 0) end
        ml.set_car_angles(cid, fc.yaw, fc.pitch, fc.roll)
    end

    -- Periodic Podium Fireworks Salvo (G toggle)
    if DevCalib.salvo_active then
        DevCalib.salvo_timer = (DevCalib.salvo_timer or 0) + step_dt
        if DevCalib.salvo_timer >= 0.85 then
            DevCalib.salvo_timer = 0
            DevCalib.fire_salvo_shot()
        end
    end

    ml.set_camera_pos(DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z)
    ml.set_camera_angles(DevCalib.cam_yaw, DevCalib.cam_pitch, 0)
end

function DevCalib.draw_hud()
    if not DevCalib.active then return end
    local sw = (ml.get_screen_size and select(1, ml.get_screen_size())) or 1920
    local box_w = math.min(1380, sw - 28)
    local eye, focus = pose_to_eye_focus(DevCalib.cam_x, DevCalib.cam_y, DevCalib.cam_z, DevCalib.cam_yaw, DevCalib.cam_pitch, 320)
    local tid   = DevCalib.obj_type_id
    local oname = DEV_OBJECT_NAMES[tid] or ("Object " .. tostring(tid))
    local p     = DevCalib.obj_params
    local aidx  = DevCalib.obj_param_idx or 1

    ml.draw_rect(14, 14, box_w, 198, 10, 14, 22, 215)
    draw_ui_text(24, 22, "DEV FREE-CAM: WASD+QE move | Arrows look | Shift=Fast Ctrl=Fine | 1/2/3=Car 0=Unfreeze | T=Cup | R=PodiumCam (Shift=Cycle) | F7=Log | F6=Exit", 120, 220, 255, 255, 0.50)
    draw_ui_text(24, 48, string.format("Eye: { %.1f, %.1f, %.1f }  Deg(yaw=%.1f pitch=%.1f)  |  Focus(320u): { %.1f, %.1f, %.1f }",
        eye[1], eye[2], eye[3], math.deg(DevCalib.cam_yaw), math.deg(DevCalib.cam_pitch), focus[1], focus[2], focus[3]), 255, 240, 150, 255, 0.54)

    draw_ui_text(24, 82, "OBJ LAB: [/]=Obj (Shift=VFX Favs) | SPACE=Spawn | V=Live Spark (Shift+V=Del) | F=Firework (Shift=CamAim) | G=Salvo | Bksp=Undo | C=Clear", 140, 255, 190, 255, 0.50)

    local ctx_str = DevCalib.obj_use_context and dev_format_context(p) or "nil"
    local status_line = string.format("Selected: [%d] %s  |  Context(9): %s %s  |  Placed: %d  |  LiveSpark: %s  |  Salvo: %s",
        tid, oname, DevCalib.obj_use_context and "ON" or "OFF", ctx_str,
        #DevCalib.spawned_objs, DevCalib.live_spark and "ON" or "OFF", DevCalib.salvo_active and "ON" or "OFF")
    draw_ui_text(24, 110, status_line, 255, 255, 255, 255, 0.54)

    local function fmt_slot(slot_num, label, val_str, active)
        local txt = string.format("%d:%s=%s", slot_num, label, val_str)
        return active and ("[" .. txt .. "]") or txt
    end
    local p1_val = tostring(p[1] or 0)
    local l1, l2, l3, l4 = "Flag1", "Flag2", "Flag3", "Flag4"
    if tid == 16 then
        l1, l2, l3, l4 = "Type", "Spd", "Var", "Freq"
        local pname = DEV_PARTICLE_NAMES[p[1] or 0]
        if pname then p1_val = p1_val .. "(" .. pname .. ")" end
    end
    local params_line = "Params (4-8 select, -/= adjust, Shift=10x):  "
        .. fmt_slot(4, l1, p1_val, aidx == 1) .. "   "
        .. fmt_slot(5, l2, tostring(p[2] or 0), aidx == 2) .. "   "
        .. fmt_slot(6, l3, tostring(p[3] or 0), aidx == 3) .. "   "
        .. fmt_slot(7, l4, tostring(p[4] or 0), aidx == 4) .. "   "
        .. fmt_slot(8, "Pitch", string.format("%.0fdeg", DevCalib.obj_pitch_deg or 0), aidx == 5)
    draw_ui_text(24, 142, params_line, 255, 208, 120, 255, 0.56)

    draw_ui_text(24, 174, "Tip: Press F8 (Mock Podium) -> F6 (Free-Cam) -> G (Fireworks Salvo) or V (Live Spark) + 4 & -/= to flip particles 0..30 live!", 185, 205, 230, 255, 0.48)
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

local function get_podium_layout(sh)
    local screen_h = sh or 1080
    local n = #(App.podium_sorted or {})
    local row_h, box_sz, font_sc
    if n <= 8 then
        row_h, box_sz, font_sc = 62, 48, 0.76
    elseif n <= 12 then
        row_h, box_sz, font_sc = 50, 40, 0.70
    else
        row_h, box_sz, font_sc = 40, 32, 0.62
    end
    local header_h = 148
    local max_win_h = screen_h - 80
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

local function draw_scrollbar(x, y, w, h, scroll_px, max_scroll_px, visible_ratio, tr, tg, tb)
    if max_scroll_px <= 0 then return end
    ml.draw_rect(x, y, w, h, 24, 28, 42, 180)
    local thumb_h = math.max(28, math.floor(h * clamp(visible_ratio, 0.1, 1.0)))
    local frac = clamp(scroll_px / max_scroll_px, 0, 1)
    local thumb_y = y + math.floor((h - thumb_h) * frac)
    ml.draw_rect(x, thumb_y, w, thumb_h, tr, tg, tb, 230)
end

function UI.draw_h_scrollbar(x, y, w, h, scroll_px, max_scroll_px, visible_ratio, tr, tg, tb)
    if max_scroll_px <= 0 then return end
    ml.draw_rect(x, y, w, h, 24, 28, 42, 180)
    local thumb_w = math.max(36, math.floor(w * clamp(visible_ratio, 0.1, 1.0)))
    local frac = clamp(scroll_px / max_scroll_px, 0, 1)
    local thumb_x = x + math.floor((w - thumb_w) * frac)
    ml.draw_rect(thumb_x, y, thumb_w, h, tr, tg, tb, 230)
end

-- Track preview image resolver (gfx/<folder>.png/.jpg/.bmp/.tga, levels/<folder>/, then Re-Volt default gfx/acclaim.bmp)
UI.track_gfx_cache = {
    scanned         = false,
    gfx_map         = {}, -- [lower_filename] = actual_filename
    paths           = {}, -- [lower_folder] = resolved_path or false
    default_checked = false,
    default_path    = false,
}

function UI.ensure_gfx_dir_scanned()
    if UI.track_gfx_cache.scanned then return end
    UI.track_gfx_cache.scanned = true
    local files = ml.list_files and ml.list_files("gfx") or nil
    if files then
        for _, fname in ipairs(files) do
            UI.track_gfx_cache.gfx_map[string.lower(fname)] = fname
        end
    end
end

function UI.try_valid_image_path(path)
    if not path or path == "" then return nil end
    if ml.file_exists and not ml.file_exists(path) then return nil end
    if ml.measure_image then
        local iw, ih = ml.measure_image(path)
        if iw and ih and iw > 0 and ih > 0 then
            return path
        end
    end
    return nil
end

function UI.resolve_track_gfx_path(stage)
    if not stage then return nil end
    local folder = stage.folder
    if (not folder or folder == "") and stage.level_id ~= nil and ml.get_level_folder then
        folder = ml.get_level_folder(stage.level_id) or ""
    end
    if not folder or folder == "" then return nil end

    local key = string.lower(folder)
    if UI.track_gfx_cache.paths[key] ~= nil then
        return UI.track_gfx_cache.paths[key] or nil
    end

    UI.ensure_gfx_dir_scanned()
    local exts = { ".png", ".jpg", ".bmp", ".tga" }
    local found = nil

    -- 1. Standard RVGL track preview in gfx/<folder>.<ext> (case-insensitive via directory listing)
    for _, ext in ipairs(exts) do
        local actual = UI.track_gfx_cache.gfx_map[key .. ext]
        if actual then
            found = UI.try_valid_image_path("gfx/" .. actual)
            if found then break end
        end
    end

    -- 2. Direct path probes in gfx/ and levels/<folder>/ (for custom tracks bundling their own preview)
    if not found then
        local prefixes = {
            "gfx/" .. folder,
            "gfx/" .. key,
            "levels/" .. folder .. "/" .. folder,
            "levels/" .. folder .. "/gfx/" .. folder,
        }
        for _, pref in ipairs(prefixes) do
            for _, ext in ipairs(exts) do
                found = UI.try_valid_image_path(pref .. ext)
                if found then break end
            end
            if found then break end
        end
    end

    UI.track_gfx_cache.paths[key] = found or false
    return found
end

function UI.resolve_default_track_gfx_path()
    if UI.track_gfx_cache.default_checked then
        return UI.track_gfx_cache.default_path or nil
    end
    UI.track_gfx_cache.default_checked = true
    UI.ensure_gfx_dir_scanned()

    local found = nil
    local exts = { ".bmp", ".png", ".jpg", ".tga" }
    for _, ext in ipairs(exts) do
        local actual = UI.track_gfx_cache.gfx_map["acclaim" .. ext]
        if actual then
            found = UI.try_valid_image_path("gfx/" .. actual)
            if found then break end
        end
    end
    if not found then
        found = UI.try_valid_image_path("gfx/acclaim.bmp")
    end

    UI.track_gfx_cache.default_path = found or false
    return found
end

function UI.format_place_ordinal(rank)
    local r = tonumber(rank)
    if not r or r < 1 then return "--" end
    local lang = ml.get_game_language and ml.get_game_language() or "English"
    if lang == "Polski" then
        return tostring(r) .. "."
    end
    local mod100 = r % 100
    if mod100 >= 11 and mod100 <= 13 then
        return tostring(r) .. "th"
    end
    local mod10 = r % 10
    if mod10 == 1 then return tostring(r) .. "st" end
    if mod10 == 2 then return tostring(r) .. "nd" end
    if mod10 == 3 then return tostring(r) .. "rd" end
    return tostring(r) .. "th"
end

function UI.truncate_ui_text(text, max_w, scale)
    local safe = sprite_safe(text or "")
    if safe == "" or not max_w or max_w <= 0 then return safe end
    local tw = measure_ui_text(safe, scale) or 0
    if tw <= max_w then return safe end
    local ell = ".."
    local len = #safe
    while len > 1 do
        len = len - 1
        local cand = safe:sub(1, len) .. ell
        local cw = measure_ui_text(cand, scale) or 0
        if cw <= max_w then
            return cand
        end
    end
    return safe:sub(1, 1)
end

function UI.truncate_colored_text(text, max_w, scale)
    local safe = sprite_safe(text or "")
    if safe == "" or not max_w or max_w <= 0 then return safe end
    local plain = safe:gsub("{%x%x%x%x%x%x}", "")
    local tw = measure_ui_text(plain, scale) or 0
    if tw <= max_w then return safe end
    local lead_tag = safe:match("^({%x%x%x%x%x%x})") or ""
    local trunc_plain = UI.truncate_ui_text(plain, max_w, scale)
    if lead_tag ~= "" then
        return lead_tag .. trunc_plain .. "{FFFFFF}"
    end
    return trunc_plain
end

function UI.draw_track_gfx_thumb(stage, x, y, w, h, alpha)
    local a = alpha or 255
    ml.draw_rect(x - 2, y - 2, w + 4, h + 4, 80, 95, 130, math.floor(a * 0.7))
    ml.draw_rect(x, y, w, h, 18, 22, 34, a)
    local path = UI.resolve_track_gfx_path(stage) or UI.resolve_default_track_gfx_path()
    if path then
        ml.draw_image(path, x, y, w, h, 255, 255, 255, a)
    else
        local lbl = (stage and stage.folder and stage.folder ~= "") and string.upper(stage.folder) or "TRACK"
        local fit = UI.truncate_ui_text(lbl, w - 8, 0.44)
        draw_centered_sprite_text(x + w / 2, y + (h - 14) / 2, fit, 145, 165, 200, a, 0.44)
    end
end

function UI.get_podium_summary_layout(sw, sh)
    local screen_w = sw or 1920
    local screen_h = sh or 1080
    local n = #(App.podium_sorted or {})
    local m = #(App.stages or {})

    local row_h, box_sz, font_sc
    if n <= 8 then
        row_h, box_sz, font_sc = 56, 44, 0.68
    elseif n <= 12 then
        row_h, box_sz, font_sc = 46, 36, 0.62
    else
        row_h, box_sz, font_sc = 38, 30, 0.56
    end

    local max_win_w = math.min(screen_w - 64, 1820)
    local pad_l     = 20
    local pad_r     = 28
    local col_pos_w = 50
    local name_w    = (screen_w >= 1600) and 220 or math.max(145, math.floor(screen_w * 0.13))
    local left_w    = col_pos_w + box_sz + 14 + name_w
    local right_w   = 104
    local sep_gap   = 12
    local base_col_w = 148

    local max_tracks_w = math.max(base_col_w, max_win_w - pad_l - left_w - sep_gap * 2 - right_w - pad_r)
    local visible_cols, max_scroll_col, track_col_w, tracks_view_w
    if m <= 0 then
        visible_cols   = 0
        max_scroll_col = 0
        track_col_w    = base_col_w
        tracks_view_w  = base_col_w
    else
        local fit_cols = math.max(1, math.floor(max_tracks_w / base_col_w))
        if m <= fit_cols then
            visible_cols   = m
            max_scroll_col = 0
            track_col_w    = clamp(math.floor(max_tracks_w / m), base_col_w, 178)
            tracks_view_w  = m * track_col_w
        else
            visible_cols   = fit_cols
            max_scroll_col = m - visible_cols
            track_col_w    = math.floor(max_tracks_w / visible_cols)
            tracks_view_w  = visible_cols * track_col_w
        end
    end

    local desired_w = pad_l + left_w + sep_gap * 2 + tracks_view_w + right_w + pad_r
    local win_w     = clamp(desired_w, math.min(max_win_w, 980), max_win_w)
    local tracks_area_w = win_w - pad_l - left_w - sep_gap * 2 - right_w - pad_r
    local tracks_offset_x = (max_scroll_col == 0 and m > 0 and tracks_area_w > tracks_view_w)
        and math.floor((tracks_area_w - tracks_view_w) / 2) or 0

    local header_h     = 198
    local max_win_h    = screen_h - 68
    local h_scrollable = (max_scroll_col > 0)
    local h_bar_h      = h_scrollable and 16 or 0
    local base_footer  = (h_scrollable and 96 or 72) + h_bar_h
    local fits_v       = (header_h + (n * row_h) + base_footer + 18) <= max_win_h
    local v_scrollable = not fits_v
    local footer_h     = ((v_scrollable or h_scrollable) and 98 or 72) + h_bar_h
    local max_list_h   = math.max(row_h, max_win_h - header_h - footer_h - 10)
    local visible_rows = (n > 0) and math.min(n, math.max(1, math.floor(max_list_h / row_h))) or 0
    local max_scroll_row = math.max(0, n - visible_rows)
    local viewport_h   = math.max(row_h, visible_rows * row_h)
    local win_h = (max_scroll_row == 0)
        and math.min(max_win_h, header_h + math.max(row_h, n * row_h) + footer_h + 16)
        or (header_h + viewport_h + footer_h + 14)

    return {
        n               = n,
        m               = m,
        row_h           = row_h,
        box_sz          = box_sz,
        font_sc         = font_sc,
        pad_l           = pad_l,
        pad_r           = pad_r,
        col_pos_w       = col_pos_w,
        name_w          = name_w,
        left_w          = left_w,
        right_w         = right_w,
        sep_gap         = sep_gap,
        track_col_w     = track_col_w,
        tracks_view_w   = tracks_view_w,
        tracks_area_w   = tracks_area_w,
        tracks_offset_x = tracks_offset_x,
        visible_cols    = visible_cols,
        max_scroll_col  = max_scroll_col,
        header_h        = header_h,
        h_bar_h         = h_bar_h,
        footer_h        = footer_h,
        visible_rows    = visible_rows,
        max_scroll_row  = max_scroll_row,
        viewport_h      = viewport_h,
        win_w           = win_w,
        win_h           = win_h,
    }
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

local function draw_bold_centered_text(cx, y, text, r, g, b, a, scale)
    local safe = sprite_safe(text)
    local shadow_safe = safe:gsub("{%x%x%x%x%x%x}", "")
    local tw = measure_ui_text(safe, scale) or 0
    local x  = cx - tw / 2
    -- True dark drop shadow (color tags stripped) + subtle 1px bold double-pass
    draw_ui_text(x + 3, y + 3, shadow_safe, 8, 10, 16, math.floor((a or 255) * 0.85), scale)
    draw_ui_text(x + 1, y,     safe, r, g, b, a or 255, scale)
    draw_ui_text(x,     y,     safe, r, g, b, a or 255, scale)
end

-- Native big red 1st/2nd/3rd sprites from gfx/font.bmp (measured at 256x256 base; auto-scales for HD font.bmp)
local FONT_BMP_PLACE_RECTS = {
    [1] = {
        digit  = { x = 36, y = 134, w = 27, h = 51 }, -- Big red "1"
        suffix = { x = 64, y = 194, w = 22, h = 23 }, -- Gold "st"
    },
    [2] = {
        digit  = { x = 64, y = 134, w = 31, h = 51 }, -- Big red "2"
        suffix = { x = 64, y = 226, w = 30, h = 23 }, -- Gold "nd"
    },
    [3] = {
        digit  = { x = 96, y = 134, w = 31, h = 51 }, -- Big red "3"
        suffix = { x = 96, y = 194, w = 24, h = 23 }, -- Gold "rd"
    },
}

local GAME_FONT_BMO_PATH = "gfx/font.bmo"
local font_gfx_checked = false
local font_gfx_path, font_gfx_w, font_gfx_h = nil, nil, nil

local function resolve_podium_font_gfx()
    if font_gfx_checked then
        return font_gfx_path, font_gfx_w, font_gfx_h
    end
    font_gfx_checked = true
    local ui_cfg = PODIUM_CONFIG.reveal_ui or {}
    local candidates = {}
    if ui_cfg.prefer_font_bmo ~= false then
        candidates[#candidates + 1] = GAME_FONT_BMO_PATH
    end
    candidates[#candidates + 1] = GAME_SPRITE_FONT_PATH

    for _, path in ipairs(candidates) do
        if (not ml.file_exists) or ml.file_exists(path) then
            local iw, ih = ml.measure_image(path)
            if iw and ih and iw > 0 and ih > 0 then
                font_gfx_path, font_gfx_w, font_gfx_h = path, iw, ih
                log_info(string.format("Podium place GFX loaded '%s' (%dx%d).", path, iw, ih))
                return font_gfx_path, font_gfx_w, font_gfx_h
            else
                log_info(string.format("Podium place GFX could not load '%s' via ml.measure_image (trying fallback).", path))
            end
        end
    end
    return nil, nil, nil
end

local function draw_podium_place_gfx(cx, top_y, place, scale, fallback_text, fb_col)
    local ui_cfg = PODIUM_CONFIG.reveal_ui or {}
    local spec   = FONT_BMP_PLACE_RECTS[place]
    if ui_cfg.use_font_bmp_gfx ~= false and spec and ml.draw_image_part and ml.measure_image then
        local gpath, gw, gh = resolve_podium_font_gfx()
        if gpath and gw and gh then
            local sx = gw / 256.0
            local sy = gh / 256.0
            local d  = spec.digit
            local s  = spec.suffix
            local gap = ui_cfg.suffix_gap or 4
            local dw, dh     = d.w * scale, d.h * scale
            local sw_s, sh_s = s.w * scale, s.h * scale
            local total_w    = dw + gap + sw_s
            local start_x    = cx - total_w / 2
            local suf_y      = top_y + dh * (ui_cfg.suffix_y_offset_ratio or 0.54)

            -- Draw big red digit + matching-scale suffix directly from gfx/font.bmo (or gfx/font.bmp)
            ml.draw_image_part(
                gpath,
                start_x, top_y, dw, dh,
                d.x * sx, d.y * sy, d.w * sx, d.h * sy,
                255, 255, 255, 255
            )
            ml.draw_image_part(
                gpath,
                start_x + dw + gap, suf_y, sw_s, sh_s,
                s.x * sx, s.y * sy, s.w * sx, s.h * sy,
                255, 255, 255, 255
            )
            return dh
        end
    end

    -- Fallback if gfx/font.bmp is unavailable (e.g. RVGL Launcher packs/)
    local fb_sc = (place == 1) and 1.55 or 1.25
    draw_bold_centered_text(cx, top_y + 10, fallback_text, fb_col[1], fb_col[2], fb_col[3], 255, fb_sc)
    return 72 * fb_sc
end

local function draw_podium_skip_hint(sw, sh)
    local hint = podium_text("showcase_hint", "podium_skip_hint")
    local safe = sprite_safe(hint)
    local tw = measure_ui_text(safe, 0.58) or 360
    local bx = (sw - tw) / 2 - 20
    local by = sh - 54
    ml.draw_rect(bx, by - 6, tw + 40, 36, 10, 12, 20, 145)
    draw_centered_sprite_text(sw / 2, by, hint, 215, 225, 240, 215, 0.58)
end

local function draw_podium_final_standings(dt, sw, sh, tr, tg, tb, rt)
    local sorted = App.podium_sorted or {}
    local lay    = get_podium_layout(sh)
    local n      = lay.n
    local row_h  = lay.row_h
    local box_sz = lay.box_sz
    local font_sc = lay.font_sc
    local win_w  = math.min(1260, sw - 120)
    local win_h  = lay.win_h
    local wx     = (sw - win_w) / 2
    local wy     = (sh - win_h) / 2
    local scrollable = (lay.max_scroll > 0)

    App.podium_scroll_row = clamp(App.podium_scroll_row or 0, 0, lay.max_scroll)
    local target_scroll_px = App.podium_scroll_row * row_h
    local lerp_rate = math.min(1.0, (dt or 0.016) * 14.0)
    App.podium_scroll_visual = (App.podium_scroll_visual or 0) + (target_scroll_px - (App.podium_scroll_visual or 0)) * lerp_rate
    if math.abs(target_scroll_px - App.podium_scroll_visual) < 0.5 then
        App.podium_scroll_visual = target_scroll_px
    end

    -- Translucent backdrop so the live 3D podium stays visible behind the full-screen table
    ml.draw_rect(0, 0, sw, sh, 6, 8, 14, 155)
    ml.draw_rect(wx - 10, wy - 10, win_w + 20, win_h + 20, 12, 15, 24, 215)
    draw_frame(wx, wy, win_w, win_h, 230, 194, 0, 255, 1.0)

    draw_centered_sprite_text(sw / 2, wy + 18, App.cup_name .. " - " .. Locale.t("podium_standings"), 255, 215, 70, 255, 0.88)
    local champ = sorted[1]
    if champ then
        draw_centered_sprite_text(sw / 2, wy + 58, Locale.t("podium_champion", format_podium_racer_name(champ, rt.human_count)), 255, 255, 255, 255, 0.78)
    end

    -- Single-column headers (Rank, Carbox, Racer, Total Points, Wins, Best Finish)
    local col_pos  = wx + 32
    local col_box  = wx + 92
    local col_name = wx + 92 + box_sz + 18
    local col_pts  = wx + math.floor(win_w * 0.67)
    local col_wins = wx + math.floor(win_w * 0.79)
    local col_best = wx + math.floor(win_w * 0.885)
    local hdr_y    = wy + 106

    draw_ui_text(col_pos,  hdr_y, Locale.ts("col_pos"),   160, 200, 255, 255, 0.62)
    draw_ui_text(col_name, hdr_y, Locale.ts("col_racer"), 160, 200, 255, 255, 0.62)
    draw_ui_text(col_pts,  hdr_y, Locale.ts("col_pts"),   160, 200, 255, 255, 0.62)
    draw_ui_text(col_wins, hdr_y, Locale.ts("col_wins"),  160, 200, 255, 255, 0.62)
    draw_ui_text(col_best, hdr_y, Locale.ts("col_best"),  160, 200, 255, 255, 0.62)

    local list_top   = wy + lay.header_h
    local viewport_h = lay.viewport_h
    local row_bg_w   = scrollable and (win_w - 54) or (win_w - 40)

    if scrollable and ml.set_clip_rect then
        ml.set_clip_rect(wx + 16, list_top, win_w - 36, viewport_h)
    end

    for idx, entry in ipairs(sorted) do
        local ry = list_top + (idx - 1) * row_h - (scrollable and App.podium_scroll_visual or 0)
        if (not scrollable) or (ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4) then
            if entry.is_human then
                local pc = PLAYER_RGB[entry.player_id] or { 90, 180, 255 }
                ml.draw_rect(wx + 20, ry + 2, row_bg_w, row_h - 4, pc[1], pc[2], pc[3], 55)
            else
                ml.draw_rect(wx + 20, ry + 2, row_bg_w, row_h - 4, 30, 36, 52, 95)
            end

            local text_y = ry + (row_h - 24) / 2
            local rc = get_standing_rank_color(idx)
            draw_ui_text(col_pos, text_y, string.format("%2d.", idx), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)
            draw_carbox_by_model(entry.model_id, col_box, ry + (row_h - box_sz) / 2, box_sz, box_sz, 255, 255, 255, 255)

            local name_str = format_podium_racer_name(entry, rt.human_count, rc.hex)
            draw_ui_text(col_name, text_y, sprite_safe(name_str), 255, 255, 255, 255, font_sc)

            draw_ui_text(col_pts,  text_y, tostring(entry.points or 0), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)
            draw_ui_text(col_wins, text_y, tostring(entry.wins or 0), 220, 230, 245, 255, font_sc)
            local best_str = (entry.best_place and entry.best_place < 900) and ("#" .. tostring(entry.best_place)) or "--"
            draw_ui_text(col_best, text_y, best_str, 200, 215, 235, 255, font_sc)
        end
    end

    if scrollable and ml.clear_clip_rect then
        ml.clear_clip_rect()
    end

    if scrollable then
        draw_scrollbar(
            wx + win_w - 24, list_top + 2, 7, viewport_h - 4,
            App.podium_scroll_visual, lay.max_scroll * row_h,
            lay.visible_rows / math.max(1, n),
            230, 194, 0
        )
        local first_vis = App.podium_scroll_row + 1
        local last_vis  = math.min(n, App.podium_scroll_row + lay.visible_rows)
        draw_centered_sprite_text(sw / 2, wy + win_h - 84, Locale.t("scroll_hint", first_vis, last_vis, n), 175, 215, 255, 255, 0.58)
        draw_centered_sprite_text(sw / 2, wy + win_h - 48, Locale.t("podium_standings_next_hint"), 255, 225, 85, 255, 0.68)
    else
        draw_centered_sprite_text(sw / 2, wy + win_h - 50, Locale.t("podium_standings_next_hint"), 255, 225, 85, 255, 0.70)
    end
end

function UI.draw_podium_race_summary(dt, sw, sh, tr, tg, tb, rt)
    local sorted = App.podium_sorted or {}
    local stages = App.stages or {}
    local lay    = UI.get_podium_summary_layout(sw, sh)
    local n      = lay.n
    local m      = lay.m
    local row_h  = lay.row_h
    local box_sz = lay.box_sz
    local font_sc = lay.font_sc
    local win_w  = lay.win_w
    local win_h  = lay.win_h
    local wx     = (sw - win_w) / 2
    local wy     = (sh - win_h) / 2

    local v_scrollable = (lay.max_scroll_row > 0)
    local h_scrollable = (lay.max_scroll_col > 0)

    App.podium_summary_scroll_row = clamp(App.podium_summary_scroll_row or 0, 0, lay.max_scroll_row)
    App.podium_summary_scroll_col = clamp(App.podium_summary_scroll_col or 0, 0, lay.max_scroll_col)

    local lerp_rate = math.min(1.0, (dt or 0.016) * 14.0)
    local target_y_px = App.podium_summary_scroll_row * row_h
    App.podium_summary_scroll_row_vis = (App.podium_summary_scroll_row_vis or 0) + (target_y_px - (App.podium_summary_scroll_row_vis or 0)) * lerp_rate
    if math.abs(target_y_px - App.podium_summary_scroll_row_vis) < 0.5 then
        App.podium_summary_scroll_row_vis = target_y_px
    end

    local target_x_px = App.podium_summary_scroll_col * lay.track_col_w
    App.podium_summary_scroll_col_vis = (App.podium_summary_scroll_col_vis or 0) + (target_x_px - (App.podium_summary_scroll_col_vis or 0)) * lerp_rate
    if math.abs(target_x_px - App.podium_summary_scroll_col_vis) < 0.5 then
        App.podium_summary_scroll_col_vis = target_x_px
    end

    local scroll_y_vis = v_scrollable and App.podium_summary_scroll_row_vis or 0
    local scroll_x_vis = h_scrollable and App.podium_summary_scroll_col_vis or 0

    -- Translucent backdrop matching Stage 11 so the live 3D podium stays visible behind the table
    ml.draw_rect(0, 0, sw, sh, 6, 8, 14, 155)
    ml.draw_rect(wx - 10, wy - 10, win_w + 20, win_h + 20, 12, 15, 24, 218)
    draw_frame(wx, wy, win_w, win_h, 230, 194, 0, 255, 1.0)

    draw_centered_sprite_text(sw / 2, wy + 16, App.cup_name .. " - " .. Locale.t("podium_race_summary"), 255, 215, 70, 255, 0.84)
    local champ = sorted[1]
    if champ then
        draw_centered_sprite_text(sw / 2, wy + 52, Locale.t("podium_champion", format_podium_racer_name(champ, rt.human_count)), 255, 255, 255, 255, 0.72)
    end

    -- 3-zone frozen layout: Left (#, Carbox, Racer) | Middle (2D Scrollable Tracks) | Right (Total PTS)
    local left_x         = wx + lay.pad_l
    local col_pos        = left_x + 4
    local col_box        = left_x + lay.col_pos_w
    local col_name       = col_box + box_sz + 10
    local sep_l_x        = left_x + lay.left_w + math.floor(lay.sep_gap / 2)
    local tracks_clip_x  = left_x + lay.left_w + lay.sep_gap
    local tracks_clip_w  = lay.tracks_area_w
    local tracks_start_x = tracks_clip_x + lay.tracks_offset_x
    local sep_r_x        = tracks_clip_x + tracks_clip_w + math.floor(lay.sep_gap / 2)
    local right_x        = tracks_clip_x + tracks_clip_w + lay.sep_gap
    local right_cx       = right_x + lay.right_w / 2

    local hdr_top        = wy + 86
    local list_top       = wy + lay.header_h
    local hdr_h          = list_top - hdr_top - 4
    local viewport_h     = lay.viewport_h
    local row_bg_x       = wx + 16
    local row_bg_w       = (right_x + lay.right_w) - row_bg_x

    -- Frozen Left & Right column headers
    local side_hdr_y = list_top - 30
    draw_ui_text(col_pos,  side_hdr_y, Locale.ts("col_pos"),   160, 200, 255, 255, 0.58)
    draw_ui_text(col_name, side_hdr_y, Locale.ts("col_racer"), 160, 200, 255, 255, 0.58)
    draw_centered_sprite_text(right_cx, side_hdr_y, Locale.t("col_total"), 255, 215, 70, 255, 0.58)

    -- Horizontally clipped Track Headers (#s + gfx thumbnail + short track name)
    if m > 0 then
        if ml.set_clip_rect then
            ml.set_clip_rect(tracks_clip_x, hdr_top, tracks_clip_w, hdr_h)
        end
        local thumb_w = math.min(92, lay.track_col_w - 22)
        local thumb_h = 52
        for s = 1, m do
            local st = stages[s]
            local col_x = tracks_start_x + (s - 1) * lay.track_col_w - scroll_x_vis
            if col_x + lay.track_col_w >= tracks_clip_x - 4 and col_x <= tracks_clip_x + tracks_clip_w + 4 then
                local col_mid = col_x + lay.track_col_w / 2
                if s % 2 == 0 then
                    ml.draw_rect(col_x, hdr_top, lay.track_col_w, hdr_h, 255, 255, 255, 10)
                end
                draw_centered_sprite_text(col_mid, hdr_top + 2, "#" .. tostring(s), 255, 215, 70, 255, 0.54)
                UI.draw_track_gfx_thumb(st, math.floor(col_mid - thumb_w / 2), hdr_top + 24, thumb_w, thumb_h, 255)
                local raw_tname = (st and st.name and st.name ~= "") and st.name or ((st and st.folder) or ("Track " .. tostring(s)))
                local short_tname = UI.truncate_ui_text(raw_tname, lay.track_col_w - 10, 0.42)
                draw_centered_sprite_text(col_mid, hdr_top + 82, short_tname, 185, 215, 255, 255, 0.42)
            end
        end
        if ml.clear_clip_rect then
            ml.clear_clip_rect()
        end

        -- Edge arrows when more tracks exist off-screen to the left or right
        if h_scrollable then
            local arrow_y = hdr_top + 40
            if App.podium_summary_scroll_col > 0 then
                draw_ui_text(tracks_clip_x - 10, arrow_y, "<", 255, 215, 70, 235, 0.56)
            end
            if App.podium_summary_scroll_col < lay.max_scroll_col then
                draw_ui_text(tracks_clip_x + tracks_clip_w + 1, arrow_y, ">", 255, 215, 70, 235, 0.56)
            end
        end
    end

    -- PASS 1: Vertically clipped row strips & Frozen Left Pane (#, Carbox, Racer Name)
    if ml.set_clip_rect then
        ml.set_clip_rect(row_bg_x - 2, list_top, row_bg_w + 4, viewport_h)
    end
    for idx, entry in ipairs(sorted) do
        local ry = list_top + (idx - 1) * row_h - scroll_y_vis
        if ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4 then
            if entry.is_human then
                local pc = PLAYER_RGB[entry.player_id] or { 90, 180, 255 }
                ml.draw_rect(row_bg_x, ry + 2, row_bg_w, row_h - 4, pc[1], pc[2], pc[3], 58)
            elseif idx % 2 == 0 then
                ml.draw_rect(row_bg_x, ry + 2, row_bg_w, row_h - 4, 22, 27, 40, 100)
            else
                ml.draw_rect(row_bg_x, ry + 2, row_bg_w, row_h - 4, 32, 38, 56, 100)
            end

            local _, th = measure_ui_text("Ag", font_sc)
            local text_y = ry + (row_h - (th or 20)) / 2
            local rc = get_standing_rank_color(idx)
            draw_ui_text(col_pos, text_y, string.format("%2d.", idx), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)
            draw_carbox_by_model(entry.model_id, col_box, ry + (row_h - box_sz) / 2, box_sz, box_sz, 255, 255, 255, 255)

            local name_str = format_podium_racer_name(entry, rt.human_count, rc.hex)
            local fit_name = UI.truncate_colored_text(name_str, lay.name_w, font_sc)
            draw_ui_text(col_name, text_y, fit_name, 255, 255, 255, 255, font_sc)
        end
    end
    if ml.clear_clip_rect then
        ml.clear_clip_rect()
    end

    -- PASS 2: 2D Clipped Track Cells (Place + colored "(+pts)")
    if m > 0 then
        if ml.set_clip_rect then
            ml.set_clip_rect(tracks_clip_x, list_top, tracks_clip_w, viewport_h)
        end

        -- Subtle alternating column strips & vertical column gridlines
        for s = 1, m do
            local col_x = tracks_start_x + (s - 1) * lay.track_col_w - scroll_x_vis
            if col_x + lay.track_col_w >= tracks_clip_x - 4 and col_x <= tracks_clip_x + tracks_clip_w + 4 then
                if s % 2 == 0 then
                    ml.draw_rect(col_x, list_top, lay.track_col_w, viewport_h, 255, 255, 255, 9)
                end
                if s > 1 then
                    ml.draw_rect(col_x, list_top, 1, viewport_h, 140, 165, 210, 36)
                end
            end
        end

        local base_cell_sc = math.min(font_sc, 0.56)
        local max_cell_w   = lay.track_col_w - 10
        local results_2d   = App.stage_results or {}

        for idx, entry in ipairs(sorted) do
            local ry = list_top + (idx - 1) * row_h - scroll_y_vis
            if ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4 then
                for s = 1, m do
                    local col_x = tracks_start_x + (s - 1) * lay.track_col_w - scroll_x_vis
                    if col_x + lay.track_col_w >= tracks_clip_x - 4 and col_x <= tracks_clip_x + tracks_clip_w + 4 then
                        local col_mid = col_x + lay.track_col_w / 2
                        local st_map  = results_2d[s]
                        local rec     = st_map and st_map[entry.slot] or nil

                        if not rec then
                            local _, th = measure_ui_text("--", base_cell_sc)
                            draw_centered_sprite_text(col_mid, ry + (row_h - (th or 18)) / 2, "--", 125, 135, 155, 220, base_cell_sc)
                        elseif rec.skipped or not rec.place then
                            local sk_lbl = Locale.ts("summary_skip_cell")
                            local _, th = measure_ui_text(sk_lbl, base_cell_sc)
                            draw_centered_sprite_text(col_mid, ry + (row_h - (th or 18)) / 2, sk_lbl, 145, 152, 168, 225, base_cell_sc)
                        else
                            local place_str = UI.format_place_ordinal(rec.place)
                            local pts_val   = rec.points or 0
                            local pts_str   = string.format("(+%d)", pts_val)

                            local cell_sc = base_cell_sc
                            local gap_px  = 5
                            local w1, h1  = measure_ui_text(place_str, cell_sc)
                            local w2      = measure_ui_text(pts_str, cell_sc)
                            local tot_w   = (w1 or 0) + gap_px + (w2 or 0)
                            if tot_w > max_cell_w and tot_w > 0 then
                                cell_sc = math.max(0.36, cell_sc * (max_cell_w / tot_w))
                                gap_px  = 4
                                w1, h1  = measure_ui_text(place_str, cell_sc)
                                w2      = measure_ui_text(pts_str, cell_sc)
                                tot_w   = (w1 or 0) + gap_px + (w2 or 0)
                            end

                            local start_x = col_mid - tot_w / 2
                            local cell_y  = ry + (row_h - (h1 or 18)) / 2

                            local pr, pg, pb = 220, 228, 240
                            if rec.place == 1 then
                                pr, pg, pb = 255, 220, 70
                            elseif rec.place == 2 then
                                pr, pg, pb = 215, 228, 245
                            elseif rec.place == 3 then
                                pr, pg, pb = 235, 165, 95
                            end

                            local gr, gg, gb = 135, 145, 160
                            if pts_val > 0 then
                                gr, gg, gb = 90, 255, 120
                            end

                            draw_ui_text(start_x, cell_y, place_str, pr, pg, pb, 255, cell_sc)
                            draw_ui_text(start_x + (w1 or 0) + gap_px, cell_y, pts_str, gr, gg, gb, 255, cell_sc)
                        end
                    end
                end
            end
        end

        if ml.clear_clip_rect then
            ml.clear_clip_rect()
        end
    end

    -- PASS 3: Vertically clipped Frozen Right Pane (Total Points)
    if ml.set_clip_rect then
        ml.set_clip_rect(right_x - 2, list_top, lay.right_w + 4, viewport_h)
    end
    ml.draw_rect(right_x, list_top, lay.right_w, viewport_h, 230, 194, 0, 14)
    for idx, entry in ipairs(sorted) do
        local ry = list_top + (idx - 1) * row_h - scroll_y_vis
        if ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4 then
            local _, th = measure_ui_text("0", font_sc)
            local text_y = ry + (row_h - (th or 20)) / 2
            local rc = get_standing_rank_color(idx)
            draw_centered_sprite_text(right_cx, text_y, tostring(entry.points or 0), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)
        end
    end
    if ml.clear_clip_rect then
        ml.clear_clip_rect()
    end

    -- Crisp divider rules on top of row strips separating header, frozen panes, and track scroll area
    ml.draw_rect(row_bg_x, list_top - 3, row_bg_w, 2, 230, 194, 0, 145)
    ml.draw_rect(sep_l_x, hdr_top + 2, 1, (list_top + viewport_h) - (hdr_top + 2), 160, 190, 235, 115)
    ml.draw_rect(sep_r_x, hdr_top + 2, 1, (list_top + viewport_h) - (hdr_top + 2), 230, 194, 0, 135)

    -- Vertical scrollbar (right edge)
    if v_scrollable then
        draw_scrollbar(
            wx + win_w - 20, list_top + 2, 7, viewport_h - 4,
            scroll_y_vis, lay.max_scroll_row * row_h,
            lay.visible_rows / math.max(1, n),
            230, 194, 0
        )
    end

    -- Horizontal scrollbar (below track columns)
    if h_scrollable then
        UI.draw_h_scrollbar(
            tracks_clip_x + 2, list_top + viewport_h + 6, tracks_clip_w - 4, 7,
            scroll_x_vis, lay.max_scroll_col * lay.track_col_w,
            lay.visible_cols / math.max(1, m),
            230, 194, 0
        )
    end

    -- Footer hints
    if v_scrollable or h_scrollable then
        local scroll_parts = {}
        if v_scrollable then
            local r1 = App.podium_summary_scroll_row + 1
            local r2 = math.min(n, App.podium_summary_scroll_row + lay.visible_rows)
            scroll_parts[#scroll_parts + 1] = Locale.t("summary_scroll_rows", r1, r2, n)
        end
        if h_scrollable then
            local c1 = App.podium_summary_scroll_col + 1
            local c2 = math.min(m, App.podium_summary_scroll_col + lay.visible_cols)
            scroll_parts[#scroll_parts + 1] = Locale.t("summary_scroll_cols", c1, c2, m)
        end
        draw_centered_sprite_text(sw / 2, wy + win_h - 84, table.concat(scroll_parts, "   |   "), 175, 215, 255, 255, 0.56)
        draw_centered_sprite_text(sw / 2, wy + win_h - 48, Locale.t("podium_hint"), 255, 225, 85, 255, 0.70)
    else
        draw_centered_sprite_text(sw / 2, wy + win_h - 50, Locale.t("podium_hint"), 255, 225, 85, 255, 0.72)
    end
end

function UI.draw_podium_overlay(dt)
    if not ensure_gui_utility() then return end
    local rt = Podium.rt
    if not rt then return end
    local sw, sh = ml.get_screen_size()
    local tr, tg, tb = get_theme_rgb()
    local sorted = App.podium_sorted or {}
    local p = rt.phase

    -- Stage 1, 2, 7, 12-glide: clean camera glides (no blocking UI)
    if p == "INIT_POSE" or p == "CAM_TO_START" or p == "CAM_TO_PODIUM" or p == "EXIT_CAM_GLIDE" then
        return
    end

    -- Stage 3: "<Championship Name> Cup finished!"
    if p == "CUP_FINISHED" then
        local msg = podium_text("cup_finished", "podium_cup_done", App.cup_name)
        local safe = sprite_safe(msg)
        local tw = measure_ui_text(safe, 1.05) or 640
        local box_w = clamp(tw + 120, 620, sw - 120)
        local box_h = 104
        local bx = (sw - box_w) / 2
        local by = 92
        ml.draw_rect(bx - 8, by - 8, box_w + 16, box_h + 16, 12, 15, 24, 200)
        draw_frame(bx, by, box_w, box_h, 230, 194, 0, 255, 1.0)
        draw_bold_centered_text(sw / 2, by + 32, msg, 255, 225, 80, 255, 1.05)
        draw_podium_skip_hint(sw, sh)
        return
    end

    -- Custom Frontend Fallback: 2D Gold / Silver / Bronze Podium Cards
    if p == "FALLBACK_2D_CARDS" then
        local top_w = math.min(1040, sw - 120)
        local top_x = (sw - top_w) / 2
        ml.draw_rect(top_x - 6, 34, top_w + 12, 84, 12, 15, 24, 195)
        draw_frame(top_x, 38, top_w, 76, 230, 194, 0, 255, 0.9)
        draw_centered_sprite_text(sw / 2, 58, podium_text("cup_finished", "podium_cup_done", App.cup_name), 255, 225, 80, 255, 0.88)

        local podium_cfg = {
            { place = 2, label = podium_text("place_2nd", "podium_place_2nd"), col = { 200, 210, 225 }, offset_x = -330, offset_y = 70, h = 340 },
            { place = 1, label = podium_text("place_1st", "podium_place_1st"), col = { 245, 205,  45 }, offset_x =    0, offset_y = 20, h = 390 },
            { place = 3, label = podium_text("place_3rd", "podium_place_3rd"), col = { 205, 130,  70 }, offset_x =  330, offset_y = 110, h = 300 },
        }
        local base_y = 170
        for _, cfg in ipairs(podium_cfg) do
            local r = sorted[cfg.place]
            if r then
                local cw = 290
                local cx = (sw / 2) + cfg.offset_x - (cw / 2)
                local cy = base_y + cfg.offset_y
                ml.draw_rect(cx - 6, cy - 6, cw + 12, cfg.h + 12, 14, 18, 30, 210)
                draw_frame(cx, cy, cw, cfg.h, cfg.col[1], cfg.col[2], cfg.col[3], 255, 1.0)
                if cfg.place == 1 then
                    draw_bold_centered_text(cx + cw / 2, cy + 20, cfg.label, cfg.col[1], cfg.col[2], cfg.col[3], 255, 1.05)
                else
                    draw_centered_sprite_text(cx + cw / 2, cy + 20, cfg.label, cfg.col[1], cfg.col[2], cfg.col[3], 255, 0.90)
                end
                draw_carbox_by_model(r.model_id, cx + (cw - 132) / 2, cy + 72, 132, 132, 255, 255, 255, 255)
                draw_centered_sprite_text(cx + cw / 2, cy + 218, format_podium_racer_name(r, rt.human_count), 255, 255, 255, 255, 0.74)
                draw_centered_sprite_text(cx + cw / 2, cy + 254, string.format("%d %s", r.points or 0, Locale.t("pts_short")), 255, 225, 90, 255, 0.70)
            end
        end
        draw_podium_skip_hint(sw, sh)
        return
    end

    -- Stages 4, 5, 6: Big red native 3rd / 2nd / 1st GFX from gfx/font.bmp + borderless larger name below
    if p == "REVEAL_3RD" or p == "REVEAL_2ND" or p == "REVEAL_1ST" then
        local sub = rt.reveal_sub
        if sub == "CAM_GLIDE" or sub == "DELAY_TITLE" then
            return
        end
        local place = (p == "REVEAL_3RD") and 3 or ((p == "REVEAL_2ND") and 2 or 1)
        local racer = sorted[place]
        local show_name = (sub == "DELAY_TROPHY" or sub == "TROPHY_DROP" or sub == "HOLD")

        local ui_cfg    = PODIUM_CONFIG.reveal_ui or {}
        local top_y     = ui_cfg.top_y or 32
        local gfx_scale = (place == 1) and (ui_cfg.gfx_scale_1st or 3.6) or (ui_cfg.gfx_scale or 3.0)
        local fb_txt, fb_col
        if place == 1 then
            fb_txt = podium_text("place_1st", "podium_place_1st")
            fb_col = { 255, 215, 45 }
        elseif place == 2 then
            fb_txt = podium_text("place_2nd", "podium_place_2nd")
            fb_col = { 225, 236, 252 }
        else
            fb_txt = podium_text("place_3rd", "podium_place_3rd")
            fb_col = { 230, 152, 86 }
        end

        local gfx_h = draw_podium_place_gfx(sw / 2, top_y, place, gfx_scale, fb_txt, fb_col)

        if show_name and racer then
            local name_txt   = format_podium_racer_name(racer, rt.human_count)
            local name_scale = (place == 1) and (ui_cfg.name_scale_1st or 1.48) or (ui_cfg.name_scale or 1.25)
            local name_y     = top_y + gfx_h + (ui_cfg.name_gap or 16)
            local nr, ng, nb = 255, 255, 255
            if place == 1 and not racer.is_human then
                nr, ng, nb = 255, 225, 95
            end
            draw_bold_centered_text(sw / 2, name_y, name_txt, nr, ng, nb, 255, name_scale)
        end
        return
    end

    -- Stage 8: Clean unobstructed 3D podium showcase + subtle skip hint
    if p == "PODIUM_SHOWCASE" then
        draw_podium_skip_hint(sw, sh)
        return
    end

    -- Stages 9 & 10: Split-Screen / Single-Player Final Messages over live PODIUM (borderless strips, 2-line centered blocks)
    if p == "FINAL_MESSAGES" or p == "MESSAGES_HOLD" then
        local mcfg       = PODIUM_CONFIG.final_msg_ui or {}
        local mult       = mcfg.scale_mult or 1.0
        local mid_y      = math.floor(sh * (mcfg.center_y_ratio or 0.45))
        local block_gap  = mcfg.block_gap or 26
        local inner_gap  = mcfg.inner_line_gap or 8
        local bg         = mcfg.bg_rgba or { 10, 12, 20, 145 }
        local pad_x      = mcfg.bg_pad_x or 28
        local pad_y      = mcfg.bg_pad_y or 12
        local max_text_w = sw - 80

        local function fit_scale(txt, base_scale)
            local sc = (base_scale or 1.0) * mult
            local tw = measure_ui_text(sprite_safe(txt), sc) or 0
            if tw > max_text_w and tw > 0 then
                sc = sc * (max_text_w / tw)
            end
            return sc
        end

        local function measure_msg_block(line1, sc1_base, line2, sc2_base)
            local sc1 = fit_scale(line1 or "", sc1_base)
            local w1, h1 = measure_ui_text(sprite_safe(line1 or ""), sc1)
            w1 = (w1 and w1 > 0) and w1 or 320
            h1 = (h1 and h1 > 0) and h1 or (32 * sc1)
            local sc2, w2, h2 = nil, 0, 0
            local inner_h = h1
            if line2 and line2 ~= "" then
                sc2 = fit_scale(line2, sc2_base or sc1_base)
                w2, h2 = measure_ui_text(sprite_safe(line2), sc2)
                w2 = (w2 and w2 > 0) and w2 or 320
                h2 = (h2 and h2 > 0) and h2 or (32 * sc2)
                inner_h = h1 + inner_gap + h2
            end
            local box_w = math.max(w1, w2) + pad_x * 2
            local box_h = inner_h + pad_y * 2
            return {
                sc1 = sc1, h1 = h1,
                sc2 = sc2, h2 = h2,
                box_w = box_w, box_h = box_h,
            }
        end

        local function draw_msg_block(top_y, m, line1, col1, line2, col2)
            ml.draw_rect((sw - m.box_w) / 2, top_y, m.box_w, m.box_h, bg[1], bg[2], bg[3], bg[4])
            local y1 = top_y + pad_y
            draw_bold_centered_text(sw / 2, y1, line1, col1[1], col1[2], col1[3], 255, m.sc1)
            if line2 and line2 ~= "" and m.sc2 then
                local y2 = y1 + m.h1 + inner_gap
                draw_bold_centered_text(sw / 2, y2, line2, col2[1], col2[2], col2[3], 255, m.sc2)
            end
        end

        local blocks = rt.msg_blocks or {}
        if rt.any_human_on_podium then
            local measured = {}
            for i, blk in ipairs(blocks) do
                local bsc
                if blk.kind == "congrats" then
                    bsc = mcfg.congrats_scale or 1.72
                elseif blk.kind == "winner" or (i == 2 and blk.kind == "podium_humans") then
                    bsc = mcfg.winner_scale or 1.42
                else
                    bsc = mcfg.others_scale or 1.18
                end
                measured[i] = measure_msg_block(blk.line1, bsc, blk.line2, bsc)
            end

            -- Anchor Block 2 (1st Winner, or 2nd/3rd Podium Human(s) if CPU won 1st) centered at mid_y;
            -- Block 1 ("Congratulations!") sits above it, remaining blocks stack cleanly below
            local m2 = measured[2]
            local y2_top = m2 and math.floor(mid_y - m2.box_h / 2) or mid_y

            -- Block 1 (slightly above center): "Congratulations!"
            if rt.msg_step >= 1 and blocks[1] and measured[1] then
                local y1_top = y2_top - block_gap - measured[1].box_h
                draw_msg_block(y1_top, measured[1], blocks[1].line1, blocks[1].col1, nil, nil)
            end

            -- Block 2 (center): Winner or Podium Human(s)
            if rt.msg_step >= 2 and blocks[2] and m2 then
                draw_msg_block(y2_top, m2, blocks[2].line1, blocks[2].col1, blocks[2].line2, blocks[2].col2)
            end

            -- Subsequent blocks (stacked below center, each appearing as its own sequential timed step)
            local next_y = y2_top + (m2 and m2.box_h or 0) + block_gap
            for i = 3, #blocks do
                if rt.msg_step >= i and measured[i] then
                    draw_msg_block(next_y, measured[i], blocks[i].line1, blocks[i].col1, blocks[i].line2, blocks[i].col2)
                end
                if measured[i] then
                    next_y = next_y + measured[i].box_h + block_gap
                end
            end
        else
            -- All human player(s) finished 4th+ (below podium) -> Single centered 2-line block
            local blk = blocks[1]
            local row1 = (blk and blk.line1) or rt.all_humans_str or ""
            local row2 = (blk and blk.line2) or podium_text("better_luck_all", "podium_better_all")
            local col1 = (blk and blk.col1) or { 255, 255, 255 }
            local col2 = (blk and blk.col2) or { 255, 210, 120 }
            local m = measure_msg_block(row1, mcfg.lose_names_scale or 1.35, row2, mcfg.lose_msg_scale or 1.45)
            local top_y = math.floor(mid_y - m.box_h / 2)
            draw_msg_block(top_y, m, row1, col1, row2, col2)
        end
        draw_podium_skip_hint(sw, sh)
        return
    end

    -- Stage 11: Full-screen Single-Column Final Championship Standings over live PODIUM
    if p == "FINAL_STANDINGS" then
        draw_podium_final_standings(dt, sw, sh, tr, tg, tb, rt)
        return
    end

    -- Stage 12: Full-screen 2D-Scrollable All-Cars & All-Races Summary over live PODIUM
    if p == "FINAL_RACE_SUMMARY" then
        UI.draw_podium_race_summary(dt, sw, sh, tr, tg, tb, rt)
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
            App.stage_results     = {}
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

    -- -dev calibration hotkeys in frontend (completely inactive outside -dev mode)
    if not ml.is_in_race() and ml.is_dev_mode_enabled and ml.is_dev_mode_enabled() then
        if key == KEY_F7 then
            DevCalib.log_snapshot("F7")
            return
        end
        if key == KEY_F6 and (App.state == "IDLE" or App.state == "PODIUM_CEREMONY") then
            DevCalib.toggle_freecam()
            return
        end
        if key == KEY_F8 and (App.state == "IDLE" or App.state == "PODIUM_CEREMONY") then
            DevCalib.start_mock_podium(ml.is_key_down(KEY_LSHIFT))
            return
        end
        if DevCalib.active then
            local shift = ml.is_key_down(KEY_LSHIFT)
            if key == KEY_0 then DevCalib.unfreeze_all_cars(); return end
            if key == KEY_1 then DevCalib.place_wincar_at_focus(0); return end
            if key == KEY_2 then DevCalib.place_wincar_at_focus(1); return end
            if key == KEY_3 then DevCalib.place_wincar_at_focus(2); return end
            if key == KEY_4 then DevCalib.select_param(1); return end
            if key == KEY_5 then DevCalib.select_param(2); return end
            if key == KEY_6 then DevCalib.select_param(3); return end
            if key == KEY_7 then DevCalib.select_param(4); return end
            if key == KEY_8 then DevCalib.select_param(5); return end
            if key == KEY_9 then DevCalib.toggle_context_enabled(); return end
            if key == KEY_MINUS or key == KEY_KP_MINUS then DevCalib.adjust_active_param(-1, shift); return end
            if key == KEY_EQUALS or key == KEY_KP_PLUS then DevCalib.adjust_active_param(1, shift); return end
            if key == KEY_LBRACKET then DevCalib.cycle_object(-1, shift); return end
            if key == KEY_RBRACKET then DevCalib.cycle_object(1, shift); return end
            if key == KEY_SPACE then DevCalib.spawn_selected_object(); return end
            if key == KEY_V then DevCalib.toggle_or_move_live_spark(shift); return end
            if key == KEY_F then DevCalib.launch_firework(shift); return end
            if key == KEY_G then DevCalib.toggle_firework_salvo(); return end
            if key == KEY_R then DevCalib.snap_to_podium_cam(shift); return end
            if key == KEY_BACKSPACE then DevCalib.undo_last_object(); return end
            if key == KEY_C then DevCalib.clear_all_objects(); return end
            if key == KEY_T then DevCalib.toggle_test_cup(); return end
            return
        end
    end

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
        if Podium.rt and Podium.rt.phase == "FINAL_STANDINGS" then
            local scroll_delta = 0
            if is_up_input(key, action) then scroll_delta = -1
            elseif is_down_input(key, action) then scroll_delta = 1
            elseif is_left_input(key, action) then scroll_delta = -6
            elseif is_right_input(key, action) then scroll_delta = 6 end

            if scroll_delta ~= 0 then
                local _, sh = ml.get_screen_size()
                local lay = get_podium_layout(sh or 1080)
                if lay.max_scroll > 0 then
                    local next_row = clamp((App.podium_scroll_row or 0) + scroll_delta, 0, lay.max_scroll)
                    if next_row ~= App.podium_scroll_row then
                        App.podium_scroll_row = next_row
                        ml.play_2d_sound(SFX.NAV, 80)
                    end
                end
                return
            end
        elseif Podium.rt and Podium.rt.phase == "FINAL_RACE_SUMMARY" then
            local fast = (ml.is_key_down and KEY_LSHIFT) and ml.is_key_down(KEY_LSHIFT) or false
            local row_delta = 0
            local col_delta = 0
            if is_up_input(key, action) then row_delta = fast and -5 or -1
            elseif is_down_input(key, action) then row_delta = fast and 5 or 1
            elseif is_left_input(key, action) then col_delta = fast and -3 or -1
            elseif is_right_input(key, action) then col_delta = fast and 3 or 1 end

            if row_delta ~= 0 or col_delta ~= 0 then
                local sw, sh = ml.get_screen_size()
                local lay = UI.get_podium_summary_layout(sw or 1920, sh or 1080)
                local moved = false
                if row_delta ~= 0 and lay.max_scroll_row > 0 then
                    local next_row = clamp((App.podium_summary_scroll_row or 0) + row_delta, 0, lay.max_scroll_row)
                    if next_row ~= App.podium_summary_scroll_row then
                        App.podium_summary_scroll_row = next_row
                        moved = true
                    end
                end
                if col_delta ~= 0 and lay.max_scroll_col > 0 then
                    local next_col = clamp((App.podium_summary_scroll_col or 0) + col_delta, 0, lay.max_scroll_col)
                    if next_col ~= App.podium_summary_scroll_col then
                        App.podium_summary_scroll_col = next_col
                        moved = true
                    end
                end
                if moved then
                    ml.play_2d_sound(SFX.NAV, 80)
                end
                return
            end
        end

        if is_accept_input(key, action) then
            Podium.handle_accept()
        elseif is_back_input(key, action) then
            Podium.jump_to_final_standings()
        end
        return
    end
end

function update(dt)
    if ml.is_in_loading_screen() then return end

    -- Frontend Menu Flow
    if not ml.is_in_race() then
        if DevCalib.active then
            DevCalib.update(dt)
        end

        if App.state == "PODIUM_CEREMONY" then
            Podium.update(dt)
            UI.draw_podium_overlay(dt)
            if DevCalib.active then DevCalib.draw_hud() end
            return
        end

        if DevCalib.active then
            DevCalib.draw_hud()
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
    DevCalib.cleanup()
    SettingsBackup.restore_all()
    Podium.rt             = nil
    App.state             = "IDLE"
    App.stage_results     = {}
    App.fade_source       = nil
    App.pending_save      = nil
    App.active_yesno_mode = nil
    App.gui20_remember    = false
end

function on_quit()
    DevCalib.cleanup()
    SettingsBackup.restore_all()
end

function shutdown()
    DevCalib.cleanup()
    SettingsBackup.restore_all()
end
