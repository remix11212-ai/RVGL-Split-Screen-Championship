-- ################################################################################################################################ --
-- #                                      RVGL Split-Screen Championship (Lua Mod)                                                # --
-- #   Requires: RVGL Build 23.1030a1 (win64) + RVGL Lua Modloader + CustomGuiUtility (custom_gui_utility.lua)                    # --
-- ################################################################################################################################ --

--@require custom_gui_utility.lua
--@priority 0

local draw_frame, draw_panel, draw_frame_text_box, draw_carbox_by_model

-- ################################################################################################################################ --
-- USER-CONFIGURABLE SETTINGS
-- ################################################################################################################################ --

local MAX_LAPS_OVERRIDE = 255  -- Maximum selectable lap override in Pre-Start UI (RVGL supports 1..2147483647)
local MAX_CUP_STAGES    = 50   -- Safety cap on tracks per cup in Pre-Start Track Management

-- Custom GUI menu transition timings (seconds; set to 0 to disable)
local MENU_ANIM_CONFIG = {
    slide_duration          = 0.35, -- Linear slide-in (from left) & slide-out (down) duration for animated custom menus
    podium_quit_gui1_park_y = 1550, -- Off-screen Y for hidden GUI 1 in 640x480 space (~1550 opens GUI 21 right after 0.35s standings slide-out; lower=earlier, higher=later)
}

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
        focus_log_distance = 500,   -- Default forward focus distance used by pose_to_eye_focus()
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
        msg_step_sec             = 2.00, -- Stage 9 delay between message parts (Option 1)
        msg_hold_sec             = 15.0, -- Stage 10 completed messages hold duration
        msg_fade_sec             = 0.20, -- Stage 9-10 per-block fade-in & fade-out duration
        msg_fade_out_stagger_sec = 0.08, -- Stage 10 per-block stagger during fade-out (0 = simultaneous)
        cards_2d_start_delay_sec   = 0.35, -- Custom-frontend 2D: brief lead-in before first card box appears
        cards_2d_content_delay_sec = 1.00, -- Custom-frontend 2D: delay from card box+title -> carbox+name+points
        cards_2d_next_place_sec    = 1.80, -- Custom-frontend 2D: delay after place content -> next place box
        cards_2d_anim_sec          = 0.38, -- Custom-frontend 2D: smooth fade + rise/drop duration per step
        cards_2d_flash_sec         = 0.85, -- Custom-frontend 2D: golden highlight flash duration on 1st-place reveal
        cards_2d_hold_sec          = 8.00, -- Custom-frontend 2D: final hold after 1st-place winner before FINAL_MESSAGES
        skip_debounce_sec   = 0.28, -- Anti double-skip debounce for ENTER/FIRE & Esc
    },

    -- 8. Editable text templates (leave nil to use podium_messages.txt / built-in Locale defaults)
    text = {
        cup_finished    = nil, -- e.g. "%s Cup finished!"
        place_3rd       = nil, -- e.g. "3rd place"
        place_2nd       = nil, -- e.g. "2nd place"
        place_1st       = nil, -- e.g. "1st place"
        congrats        = nil, -- e.g. "Congratulations!"
        winner_line     = nil, -- e.g. "You are the winner!" (overrides [winner] in podium_messages.txt if set)
        podium_humans   = nil, -- e.g. "Great podium finish!" (overrides [podium] in podium_messages.txt if set)
        better_luck_sub = nil, -- e.g. "Better luck next time!" (overrides [below_podium] in podium_messages.txt if set)
        better_luck_all = nil, -- e.g. "Better luck next time!" (overrides [all_below_podium] in podium_messages.txt if set)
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

local DATA_DIR                  = "splitscreen_championship_data"
local POINT_SCHEMES_REL         = "mods/" .. DATA_DIR .. "/point_schemes.txt"
local PODIUM_MESSAGES_REL       = "mods/" .. DATA_DIR .. "/podium_messages.txt"
local CUSTOM_CAR_CLASSES_REL    = "mods/" .. DATA_DIR .. "/custom_car_classes.txt"
local LANGUAGE_STRINGS_REL      = "mods/" .. DATA_DIR .. "/language_strings"
local SAVE_VERSION              = 2

-- Top-level GameMode registry & capability definitions.
-- Current mode is "Championship"; future modes (e.g. Knockout Tournament) can register here
-- and declare which Pre-Start rules and export formats apply to them.
local GameModes = {
    DEFAULT = "Championship",
    ORDER   = { "Championship" },
    REGISTRY = {
        Championship = {
            id                    = "Championship",
            name_key              = "gamemode_championship",
            supports_original_txt = true,
            applicable_rules = {
                cpu_count        = true,
                laps_override    = true,
                point_system     = true,
                pickups          = true,
                player_car_class = true,
                cpu_car_class    = true,
                cpu_car_pool     = true,
                cpu_custom_skins = true,
                reverse_grid     = true,
                track_editor     = true,
            },
        },
    },
    LOWER_TO_ID = {
        championship = "Championship",
    },
}

-- Case-insensitive lookup against registered GameModes; returns canonical ID or nil if invalid/empty.
function GameModes.normalize(raw)
    if raw == nil then return nil end
    local s = tostring(raw):match("^%s*(.-)%s*$")
    if s == "" then return nil end
    return GameModes.LOWER_TO_ID[string.lower(s)]
end

-- Resolves raw GameMode value:
--   - nil/empty -> GameModes.DEFAULT when allow_default ~= false (otherwise nil)
--   - non-empty -> canonical registered ID, or nil if unrecognized
function GameModes.resolve(raw, allow_default)
    if raw == nil then
        return (allow_default ~= false) and GameModes.DEFAULT or nil
    end
    local s = tostring(raw):match("^%s*(.-)%s*$")
    if s == "" then
        return (allow_default ~= false) and GameModes.DEFAULT or nil
    end
    return GameModes.LOWER_TO_ID[string.lower(s)]
end

function GameModes.get(mode_id)
    local norm = GameModes.normalize(mode_id)
    return norm and GameModes.REGISTRY[norm] or nil
end

function GameModes.is_rule_applicable(mode_id, rule_key)
    local def = GameModes.get(mode_id or GameModes.DEFAULT)
    if not def or not def.applicable_rules then return true end
    return def.applicable_rules[rule_key] == true
end

function GameModes.supports_original_txt(mode_id)
    local def = GameModes.get(mode_id or GameModes.DEFAULT)
    return (def ~= nil and def.supports_original_txt == true)
end

local KEY = {
    BACKSPACE = 8,
    TAB       = 9,
    RETURN    = 13,
    ESCAPE    = 27,
    SPACE     = 32,
    S         = 115,
    DELETE    = 127,
    F8        = 1073741889,
    KP_ENTER  = 1073741912,
    RIGHT     = 1073741903,
    LEFT      = 1073741904,
    DOWN      = 1073741905,
    UP        = 1073741906,
    LSHIFT    = 1073742049,
    RSHIFT    = 1073742053,
}

-- RVGL Lua Modloader forwards SDL_CONTROLLERBUTTONDOWN as key = 1000 + SDL_GameControllerButton
local PAD = {
    KEY_MIN    = 1000,
    KEY_MAX    = 1020,
    A          = 1000, -- SDL_CONTROLLER_BUTTON_A
    B          = 1001, -- SDL_CONTROLLER_BUTTON_B
    Y          = 1003, -- SDL_CONTROLLER_BUTTON_Y
    BACK       = 1004, -- SDL_CONTROLLER_BUTTON_BACK (View / Select)
    START      = 1006, -- SDL_CONTROLLER_BUTTON_START (Menu)
    LB         = 1009, -- SDL_CONTROLLER_BUTTON_LEFTSHOULDER
    RB         = 1010, -- SDL_CONTROLLER_BUTTON_RIGHTSHOULDER
    DPAD_UP    = 1011, -- SDL_CONTROLLER_BUTTON_DPAD_UP
    DPAD_DOWN  = 1012, -- SDL_CONTROLLER_BUTTON_DPAD_DOWN
    DPAD_LEFT  = 1013, -- SDL_CONTROLLER_BUTTON_DPAD_LEFT
    DPAD_RIGHT = 1014, -- SDL_CONTROLLER_BUTTON_DPAD_RIGHT
}

local last_input_mode = "keyboard" -- "keyboard" | "gamepad" (drives dynamic on-screen hints)

local SFX = {
    NAV            = 34,
    CONFIRM        = 30,
    CANCEL         = 29,
    FANFARE        = 4,
    TV_STATIC_PATH = "wavs/tvstatic.wav",
    TV_STATIC_GAIN = 0.55, -- Volume multiplier applied on top of player's SFX volume (0.0..1.0)
    BOXSLIDE_PATH  = "wavs/boxslide.wav",
    BOXSLIDE_GAIN  = 0.70, -- Volume multiplier for unmatched cup-filter sound (0.0..1.0)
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
    wincar4 = false,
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
    "MATCH_PLAYER_CLASS",
    "WILDCARD",
    "RATING_ROOKIE",
    "RATING_AMATEUR",
    "RATING_ADVANCED",
    "RATING_SEMIPRO",
    "RATING_PRO",
    "RATING_SUPERPRO",
    "RATING_CLOCKWORK",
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
local PRESTART_ITEM_COUNT   = 10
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
local SPRITE_DIACRITIC_MAP = {
    -- Polish
    ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ł"] = "l", ["ń"] = "n",
    ["ó"] = "o", ["ś"] = "s", ["ź"] = "z", ["ż"] = "z",
    ["Ą"] = "A", ["Ć"] = "C", ["Ę"] = "E", ["Ł"] = "L", ["Ń"] = "N",
    ["Ó"] = "O", ["Ś"] = "S", ["Ź"] = "Z", ["Ż"] = "Z",
    -- Western / Central / Northern / Eastern European Latin
    ["à"] = "a", ["á"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["å"] = "a", ["ă"] = "a", ["ā"] = "a",
    ["À"] = "A", ["Á"] = "A", ["Â"] = "A", ["Ã"] = "A", ["Ä"] = "A", ["Å"] = "A", ["Ă"] = "A", ["Ā"] = "A",
    ["æ"] = "ae", ["Æ"] = "AE", ["œ"] = "oe", ["Œ"] = "OE", ["ß"] = "ss",
    ["ç"] = "c", ["č"] = "c", ["Ç"] = "C", ["Č"] = "C",
    ["ď"] = "d", ["đ"] = "d", ["Ď"] = "D", ["Đ"] = "D",
    ["è"] = "e", ["é"] = "e", ["ê"] = "e", ["ë"] = "e", ["ě"] = "e", ["ė"] = "e", ["ē"] = "e",
    ["È"] = "E", ["É"] = "E", ["Ê"] = "E", ["Ë"] = "E", ["Ě"] = "E", ["Ė"] = "E", ["Ē"] = "E",
    ["ğ"] = "g", ["Ğ"] = "G",
    ["ì"] = "i", ["í"] = "i", ["î"] = "i", ["ï"] = "i", ["į"] = "i", ["ī"] = "i", ["ı"] = "i",
    ["Ì"] = "I", ["Í"] = "I", ["Î"] = "I", ["Ï"] = "I", ["Į"] = "I", ["Ī"] = "I", ["İ"] = "I",
    ["ĺ"] = "l", ["ľ"] = "l", ["Ĺ"] = "L", ["Ľ"] = "L",
    ["ñ"] = "n", ["ň"] = "n", ["Ñ"] = "N", ["Ň"] = "N",
    ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o", ["ø"] = "o", ["ő"] = "o",
    ["Ò"] = "O", ["Ô"] = "O", ["Õ"] = "O", ["Ö"] = "O", ["Ø"] = "O", ["Ő"] = "O",
    ["ŕ"] = "r", ["ř"] = "r", ["Ŕ"] = "R", ["Ř"] = "R",
    ["š"] = "s", ["ş"] = "s", ["ș"] = "s", ["Š"] = "S", ["Ş"] = "S", ["Ș"] = "S",
    ["ť"] = "t", ["ţ"] = "t", ["ț"] = "t", ["Ť"] = "T", ["Ţ"] = "T", ["Ț"] = "T",
    ["ù"] = "u", ["ú"] = "u", ["û"] = "u", ["ü"] = "u", ["ů"] = "u", ["ų"] = "u", ["ū"] = "u", ["ű"] = "u",
    ["Ù"] = "U", ["Ú"] = "U", ["Û"] = "U", ["Ü"] = "U", ["Ů"] = "U", ["Ų"] = "U", ["Ū"] = "U", ["Ű"] = "U",
    ["ý"] = "y", ["ÿ"] = "y", ["Ý"] = "Y", ["Ÿ"] = "Y",
    ["ž"] = "z", ["Ž"] = "Z",
}

local function sprite_safe(text)
    if not text then return "" end
    return (text:gsub("[\192-\255][\128-\191]*", function(ch)
        return SPRITE_DIACRITIC_MAP[ch] or ch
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

local function is_gamepad_key(key)
    return type(key) == "number" and key >= PAD.KEY_MIN and key <= PAD.KEY_MAX
end

local function update_last_input_mode(key)
    if is_gamepad_key(key) then
        last_input_mode = "gamepad"
    elseif type(key) == "number" and key > 0 then
        last_input_mode = "keyboard"
    end
end

-- Reserved gamepad menu buttons always perform their standard menu role even if
-- the player also bound A/B/Start/Back/D-Pad to a car driving action in RVGL.
local function is_reserved_pad_menu_button(key)
    return key == PAD.A or key == PAD.B or key == PAD.BACK or key == PAD.START
        or key == PAD.DPAD_UP or key == PAD.DPAD_DOWN
        or key == PAD.DPAD_LEFT or key == PAD.DPAD_RIGHT
end

local function is_accept_input(key, action)
    if key == KEY.RETURN or key == KEY.KP_ENTER or key == PAD.A then
        return true
    end
    if is_reserved_pad_menu_button(key) then return false end
    return action == "FIRE"
end

local function is_back_input(key, action)
    if key == KEY.ESCAPE or key == PAD.B or key == PAD.BACK or key == PAD.START then
        return true
    end
    if is_reserved_pad_menu_button(key) then return false end
    return action == "PAUSE"
end

local function is_up_input(key, action)
    if key == KEY.UP or key == PAD.DPAD_UP then
        return true
    end
    if is_reserved_pad_menu_button(key) then return false end
    return action == "ACCELERATE"
end

local function is_down_input(key, action)
    if key == KEY.DOWN or key == PAD.DPAD_DOWN then
        return true
    end
    if is_reserved_pad_menu_button(key) then return false end
    return action == "REVERSE"
end

local function is_left_input(key, action)
    if key == KEY.LEFT or key == PAD.DPAD_LEFT then
        return true
    end
    if is_reserved_pad_menu_button(key) then return false end
    return action == "LEFT"
end

local function is_right_input(key, action)
    if key == KEY.RIGHT or key == PAD.DPAD_RIGHT then
        return true
    end
    if is_reserved_pad_menu_button(key) then return false end
    return action == "RIGHT"
end

local UI = {}

UI.xf = {
    ox         = 0,
    oy         = 0,
    alpha      = 1.0,
    raw_frame  = ml.get_shared_function("custom_gui_utility::draw_frame"),
    raw_panel  = ml.get_shared_function("custom_gui_utility::draw_panel"),
    raw_carbox = ml.get_shared_function("custom_gui_utility::draw_carbox_by_model"),
}

UI.anim = {
    active      = false,
    screen      = nil,   -- "SELECT_CUP" | "PRE_START_SETTINGS" | "POST_RACE_STANDINGS" | "PODIUM_STANDINGS" | "PODIUM_SUMMARY"
    kind        = nil,   -- "slide_in" | "slide_out" | "fade_in" | "fade_out"
    elapsed     = 0,
    duration    = 0.25,
    first_frame = false,
    on_done     = nil,
}

function UI.reset_anim()
    UI.anim.active      = false
    UI.anim.screen      = nil
    UI.anim.kind        = nil
    UI.anim.elapsed     = 0
    UI.anim.duration    = 0.25
    UI.anim.first_frame = false
    UI.anim.on_done     = nil
end

function UI.is_anim_blocking(screen)
    local a = UI.anim
    return a.active and a.screen == screen and (a.kind == "slide_out" or a.kind == "fade_out")
end

function UI.start_slide_in(screen)
    local dur = (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.slide_duration) or 0
    if dur <= 0.001 then
        UI.reset_anim()
        return
    end
    UI.anim.active      = true
    UI.anim.screen      = screen
    UI.anim.kind        = "slide_in"
    UI.anim.elapsed     = 0
    UI.anim.duration    = dur
    UI.anim.first_frame = true
    UI.anim.on_done     = nil
end

function UI.start_slide_out(screen, on_done)
    local dur = (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.slide_duration) or 0
    if dur <= 0.001 then
        UI.reset_anim()
        if on_done then on_done() end
        return
    end
    UI.anim.active      = true
    UI.anim.screen      = screen
    UI.anim.kind        = "slide_out"
    UI.anim.elapsed     = 0
    UI.anim.duration    = dur
    UI.anim.first_frame = false
    UI.anim.on_done     = on_done
end

function UI.start_fade_in(screen)
    local dur = (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.fade_duration) or 0
    if dur <= 0.001 then
        UI.reset_anim()
        return
    end
    UI.anim.active      = true
    UI.anim.screen      = screen
    UI.anim.kind        = "fade_in"
    UI.anim.elapsed     = 0
    UI.anim.duration    = dur
    UI.anim.first_frame = true
    UI.anim.on_done     = nil
end

function UI.start_fade_out(screen, on_done)
    local dur = (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.fade_duration) or 0
    if dur <= 0.001 then
        UI.reset_anim()
        if on_done then on_done() end
        return
    end
    UI.anim.active      = true
    UI.anim.screen      = screen
    UI.anim.kind        = "fade_out"
    UI.anim.elapsed     = 0
    UI.anim.duration    = dur
    UI.anim.first_frame = false
    UI.anim.on_done     = on_done
end

function UI.step_anim(dt, screen, sw, sh)
    local a = UI.anim
    if not a.active or a.screen ~= screen then
        return 0, 0, 1.0, true, 1.0
    end
    if a.first_frame then
        a.first_frame = false
    else
        local step_dt = clamp(dt or 0.016, 0, 0.05)
        a.elapsed = a.elapsed + step_dt
    end
    if a.elapsed >= a.duration then
        local kind = a.kind
        local cb   = a.on_done
        UI.reset_anim()
        if kind == "slide_out" or kind == "fade_out" then
            if cb then cb() end
            return 0, 0, 0.0, false, 0.0
        end
        return 0, 0, 1.0, true, 1.0
    end

    local t = clamp(a.elapsed / a.duration, 0, 1)
    if a.kind == "slide_in" then
        return -(sw or 1920) * (1.0 - t), 0, 1.0, true, t
    elseif a.kind == "slide_out" then
        return 0, (sh or 1080) * t, 1.0, true, (1.0 - t)
    elseif a.kind == "fade_in" then
        local inv = 1.0 - t
        local alpha = 1.0 - (inv * inv)
        return 0, 0, alpha, (alpha > 0.004), alpha
    elseif a.kind == "fade_out" then
        local inv = 1.0 - t
        local alpha = inv * inv
        return 0, 0, alpha, (alpha > 0.004), alpha
    end
    return 0, 0, 1.0, true, 1.0
end

function UI.begin_xf(ox, oy, alpha)
    UI.xf.ox    = ox or 0
    UI.xf.oy    = oy or 0
    UI.xf.alpha = clamp(alpha or 1.0, 0.0, 1.0)
end

function UI.end_xf()
    UI.xf.ox    = 0
    UI.xf.oy    = 0
    UI.xf.alpha = 1.0
end

function UI.rect(x, y, w, h, r, g, b, a)
    local eff_a = math.floor((a or 255) * UI.xf.alpha)
    if eff_a <= 0 then return end
    ml.draw_rect(x + UI.xf.ox, y + UI.xf.oy, w, h, r or 255, g or 255, b or 255, eff_a)
end

function UI.image(path, x, y, w, h, r, g, b, a)
    local eff_a = math.floor((a or 255) * UI.xf.alpha)
    if eff_a <= 0 then return end
    ml.draw_image(path, x + UI.xf.ox, y + UI.xf.oy, w, h, r or 255, g or 255, b or 255, eff_a)
end

function UI.image_part(path, dx, dy, dw, dh, sx, sy, sw_src, sh_src, r, g, b, a)
    local eff_a = math.floor((a or 255) * UI.xf.alpha)
    if eff_a <= 0 then return end
    ml.draw_image_part(path, dx + UI.xf.ox, dy + UI.xf.oy, dw, dh, sx, sy, sw_src, sh_src, r or 255, g or 255, b or 255, eff_a)
end

function UI.set_clip(x, y, w, h)
    if not ml.set_clip_rect then return true end
    local sw, sh = ml.get_screen_size()
    sw = sw or 1920
    sh = sh or 1080
    local cx1 = math.floor(x + UI.xf.ox)
    local cy1 = math.floor(y + UI.xf.oy)
    local cx2 = math.floor(x + w + UI.xf.ox)
    local cy2 = math.floor(y + h + UI.xf.oy)
    if cx1 < 0 then cx1 = 0 end
    if cy1 < 0 then cy1 = 0 end
    if cx2 > sw then cx2 = sw end
    if cy2 > sh then cy2 = sh end
    local cw = cx2 - cx1
    local ch = cy2 - cy1
    if cw <= 0 or ch <= 0 then
        return false
    end
    ml.set_clip_rect(cx1, cy1, cw, ch)
    return true
end

function UI.clear_clip()
    if ml.clear_clip_rect then
        ml.clear_clip_rect()
    end
end

draw_frame_text_box = ml.get_shared_function("custom_gui_utility::draw_frame_text_box")

draw_frame = function(x, y, w, h, r, g, b, a, thickness)
    if not UI.xf.raw_frame then return end
    local eff_a = math.floor((a or 255) * UI.xf.alpha)
    if eff_a <= 0 then return end
    UI.xf.raw_frame(x + UI.xf.ox, y + UI.xf.oy, w, h, r, g, b, eff_a, thickness)
end

draw_panel = function(x, y, w, h, r, g, b, a, thickness)
    if not UI.xf.raw_panel then return end
    local eff_a = math.floor((a or 255) * UI.xf.alpha)
    if eff_a <= 0 then return end
    UI.xf.raw_panel(x + UI.xf.ox, y + UI.xf.oy, w, h, r, g, b, eff_a, thickness)
end

draw_carbox_by_model = function(model_id, x, y, w, h, r, g, b, a)
    if not UI.xf.raw_carbox then return end
    local eff_a = math.floor((a or 255) * UI.xf.alpha)
    if eff_a <= 0 then return end
    UI.xf.raw_carbox(model_id, x + UI.xf.ox, y + UI.xf.oy, w, h, r, g, b, eff_a)
end

local function ensure_gui_utility()
    if not UI.xf.raw_frame then UI.xf.raw_frame = ml.get_shared_function("custom_gui_utility::draw_frame") end
    if not UI.xf.raw_panel then UI.xf.raw_panel = ml.get_shared_function("custom_gui_utility::draw_panel") end
    if not draw_frame_text_box then draw_frame_text_box = ml.get_shared_function("custom_gui_utility::draw_frame_text_box") end
    if not UI.xf.raw_carbox then UI.xf.raw_carbox = ml.get_shared_function("custom_gui_utility::draw_carbox_by_model") end
    return UI.xf.raw_frame ~= nil and UI.xf.raw_panel ~= nil and UI.xf.raw_carbox ~= nil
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
    local eff_a = math.floor((a or 255) * UI.xf.alpha)
    if eff_a <= 0 then return end
    local sc = scale or 0.9
    local dx = x + UI.xf.ox
    local dy = y + UI.xf.oy
    if check_game_sprite_font() then
        ml.draw_game_sprite_text(dx, dy, s, r or 255, g or 255, b or 255, eff_a, sc)
    elseif ml.draw_text then
        local eff_sc = sc * get_fallback_text_scale_ratio()
        ml.draw_text(dx, dy, s, r or 255, g or 255, b or 255, eff_a, eff_sc)
    end
end

local function format_points_preview(pts, prefix, max_w, scale)
    local pfx = sprite_safe(prefix or "")
    if not pts or #pts == 0 then return pfx .. "0" end
    local parts = {}
    for i = 1, #pts do
        parts[i] = tostring(pts[i] or 0)
    end
    local full = pfx .. table.concat(parts, ",")
    if not max_w or max_w <= 0 then
        return full
    end

    local sc = scale or 0.62
    local full_w = measure_ui_text(full, sc) or 0
    if full_w <= max_w then
        return full
    end

    local best = pfx .. parts[1] .. ",..."
    local acc = pfx .. parts[1]
    for i = 1, #parts - 1 do
        if i > 1 then
            acc = acc .. "," .. parts[i]
        end
        local candidate = acc .. ",..."
        local cw = measure_ui_text(candidate, sc) or 0
        if cw <= max_w then
            best = candidate
        else
            break
        end
    end
    return best
end

-- ################################################################################################################################ --
-- MODULE 1: LOCALE
-- ################################################################################################################################ --
-- English is the only hardcoded language (default + fallback for any missing or invalid keys).
-- Any other RVGL language is loaded lazily ON DEMAND from:
--   mods/splitscreen_championship_data/language_strings/cc_mod_<languagename>.txt
-- where <languagename> matches RVGL's <RVGL>/strings/<languagename>.txt (e.g. polish.txt -> cc_mod_polish.txt).
--
-- MAINTAINER NOTE:
--   Whenever any UI text key is added, modified, or removed in STRINGS.English below,
--   update mods/splitscreen_championship_data/language_strings/cc_mod_polish.txt
--   and mods/splitscreen_championship_data/language_strings/_english_template.txt to stay in sync.

local Locale = {
    PREFIX             = "cc_mod_",
    EXT                = ".txt",
    loaded_lang        = nil,  -- last resolved ml.get_game_language() string
    loaded_dict        = nil,  -- active non-English dictionary (nil when English or no file exists)
    loaded_file        = nil,  -- active language file path (or nil)
    strings_stem_cache = nil,  -- lazily built map: display name -> GAMEDIR/strings/<stem>.txt stem
    warned_fmt_keys    = {},   -- one-time runtime format-error warning tracker
    -- Fallback map from RVGL display name (lowercase) -> GAMEDIR/strings/<stem>.txt stem
    KNOWN_RVGL_STEMS = {
        ["english"]     = "english",
        ["polski"]      = "polish",
        ["italiano"]    = "italian",
        ["euskara"]     = "basque",
        ["čeština"]     = "czech",
        ["cestina"]     = "czech",
        ["nederlands"]  = "dutch",
        ["français"]    = "french",
        ["francais"]    = "french",
        ["deutsch"]     = "german",
        ["magyar"]      = "hungarian",
        ["lietuvių"]    = "lithuanian",
        ["lietuviu"]    = "lithuanian",
        ["português"]   = "portuguese",
        ["portugues"]   = "portuguese",
        ["română"]      = "romanian",
        ["romana"]      = "romanian",
        ["srpski"]      = "serbian",
        ["slovenčina"]  = "slovak",
        ["slovencina"]  = "slovak",
        ["slovenščina"] = "slovenian",
        ["slovenscina"] = "slovenian",
        ["español"]     = "spanish",
        ["espanol"]     = "spanish",
        ["svenska"]     = "swedish",
        ["türkçe"]      = "turkish",
        ["turkce"]      = "turkish",
        ["русский"]     = "russian",
        ["українська"]  = "ukrainian",
    },
}

local STRINGS = {
    English = {
        missing_util       = "Split-Screen Championship requires CustomGuiUtility!",
        gui2_custom_champ  = "Custom Championship",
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
        tracks_count_one   = "%d Track",
        tracks_count_few   = "%d Tracks",
        tracks_count_many  = "%d Tracks",
        player_header      = "Player",
        players_header     = "Players",
        settings_header    = "CHAMPIONSHIP RULES",
        opt_cpus           = "Number of cars",
        opt_laps           = "Laps",
        opt_points         = "Point System",
        opt_pickups        = "Pickups",
        opt_player_class   = "Player Car Class",
        opt_cpu_class      = "CPU Car Class",
        opt_cpu_pool       = "CPU Car Pool",
        opt_cpu_skins      = "CPU Custom Skins",
        opt_start          = "START CHAMPIONSHIP",
        btn_edit_tracks_l1 = "Edit Cup",
        btn_edit_tracks_l2 = "Tracks",
        btn_save_cup_l1    = "Save Cup settings",
        btn_save_cup_l2    = "to the file",
        btn_reset_cup_l1   = "Reset rules/tracks",
        btn_reset_cup_l2   = "to Cup defaults",
        save_cup_soon      = "Save the Cup will be available in a future update.",
        -- Cup Saving & Unified Cup Selection
        mod_cups_empty1             = "No saved Mod Custom Cups yet.",
        mod_cups_empty2             = "Edit a cup in Pre-Start and save it with 'Mod custom cup save'!",
        mod_cups_meta_diff          = "Difficulty",
        mod_cups_meta_cars          = "Cars",
        mod_cups_meta_file          = "File",
        cup_meta_player_cars           = "Player Cars",
        cup_player_no_cars_badge       = "(NO CARS INSTALLED)",
        cup_missing_cars_none_title    = "MISSING REQUIRED CARS",
        cup_missing_cars_none_l1       = "None of the required cars exist in the game.",
        cup_missing_cars_none_l2       = "This Cup can still be played as an unofficial Cup.",
        cup_missing_cars_partial_title = "SOME CARS ARE MISSING",
        cup_missing_cars_partial_l1    = "Some cars are missing, so the cup experience might not be as originally planned.",
        cup_missing_cars_list          = "Missing cars: %s",
        cup_missing_cars_hint          = "ENTER: Continue | ESC: Back",
        cup_missing_cars_hint_pad   = "A: Continue | B: Back",
        gui5_restricted_banner      = "This Cup has restricted car selection",
        gui5_restricted_banner_one  = "This Cup has restricted car selection: %s (1 car)",
        gui5_restricted_banner_many = "This Cup has restricted car selection: %s (%d cars)",
        prestart_player_invalid_tag = "(INVALID CAR)",
        mod_cups_missing_badge      = "MISSING TRACKS",
        cup_sel_title               = "SELECT CHAMPIONSHIP",
        cup_badge_stock             = "STOCK",
        cup_badge_game              = "Custom",
        cup_badge_mod_custom        = "Mod",
        cup_badge_parse_error       = "PARSE ERROR",
        cup_filter_all              = "All",
        cup_filter_original         = "Original Cups",
        cup_filter_mod_custom       = "Mod Custom Cups",
        cup_parse_error_line        = "Cannot parse Cup file, error in line %d",
        cup_parse_error_hint        = "Fix or remove this .modcup file in a text editor.",
        cup_parse_error_close       = "ENTER / ESC: Close",
        cup_parse_error_close_pad   = "A / B: Close",
        cup_embedded_class_fallback = "Cup custom CPU class '%s' has no installed cars; using Cup Classes.",
        cup_embedded_class_suffix   = "%s (Cup)",
        cup_search_label            = "Filter",
        cup_search_placeholder      = "Type to filter cups...",
        cup_search_no_match         = "No matching cups",
        cup_search_no_match_sub     = "Press BACKSPACE or ESC to clear filter.",
        cup_stage_missing           = "(MISSING)",
        cup_sel_hint                = "L/R: Cup | U/D: Tracks | TYPE: Filter | TAB: Source | DEL: Delete | ENTER: Select | ESC: Back",
        cup_sel_hint_pad            = "D-PAD L/R: Cup | U/D: Tracks | Y: Source | A: Select | B: Back",
        cup_sel_hint_clear          = "L/R: Cup | U/D: Tracks | BS/ESC: Clear Filter | TAB: Source | DEL: Delete | ENTER: Select",
        cup_sel_hint_clear_pad      = "D-PAD L/R: Cup | U/D: Tracks | B: Clear Filter | Y: Source | A: Select",
        cup_del_confirm_title       = "DELETE CUP",
        cup_del_confirm_msg         = "Are you sure you want to delete cup '%s'?",
        cup_del_confirm_hint        = "LEFT/RIGHT: Choose | ENTER: Confirm | ESC: Cancel",
        cup_del_confirm_hint_pad    = "D-PAD L/R: Choose | A: Confirm | B: Cancel",
        cup_del_cannot_title        = "CANNOT DELETE CUP",
        cup_del_cannot_vanilla      = "Vanilla stock cups (Bronze - Platinum) cannot be deleted.",
        cup_del_cannot_cups_dir     = "Cups in the game 'cups/' directory cannot be deleted from inside the mod due to RVGL Lua limitations. Please delete this file manually:",
        cup_del_done_title          = "CUP DELETED",
        cup_del_done_msg            = "Cup '%s' deleted. To fully clean up, remove the leftover file manually:",
        cup_del_failed_msg          = "Failed to delete cup file '%s'.",
        cup_del_ok_hint             = "ENTER / ESC: Close",
        cup_del_ok_hint_pad         = "A / B: Close",
        save_blocked_title          = "CANNOT SAVE CUP",
        save_blocked_missing_tracks = "Resolve all missing tracks before saving (%d missing).",
        save_blocked_no_changes     = "No modifications made to the cup (requires (CR) or (MOD) changes).",
        save_blocked_cars_range     = "Original cup requires 4 to 16 total cars (current: %d).",
        save_blocked_tracks_max     = "Original cup supports at most %d tracks (current: %d).",
        save_blocked_class          = "CPU Car Class '%s' is not supported in Original RVGL cup files.",
        save_blocked_player_class   = "Player Car Class '%s' is only supported in .modcup format.",
        save_blocked_gamemode       = "GameMode '%s' is not supported in Original RVGL cup files.",
        save_blocked_player_rating  = "Match Players Cars requires at least one player in a standard class (Rookie - Super Pro).",
        gamemode_championship       = "Championship",
        save_blocked_no_stages      = "Cup must contain at least 1 track.",
        start_blocked_title         = "CANNOT START CHAMPIONSHIP",
        start_blocked_no_stages     = "Cup must contain at least 1 track. Use 'Edit Cup Tracks' to add tracks.",
        start_blocked_missing       = "Resolve all missing tracks before starting (%d missing). Use 'Edit Cup Tracks' to replace or remove them.",
        start_blocked_player_cars_hdr     = "Player car(s) do not match the selected Player Car Class:",
        start_blocked_player_entry_sp     = "%s - %s",
        start_blocked_player_entry_ss     = "P%d (%s) - %s",
        start_blocked_allowed_cars        = "Allowed cars: %s",
        start_blocked_player_fix_hint     = "Press ESC to change car(s) in Car Selection or adjust Player Car Class.",
        start_blocked_player_fix_hint_pad = "Press B to change car(s) in Car Selection or adjust Player Car Class.",
        blocked_missing_list        = "Missing track(s): %s",
        prestart_missing_count      = "(%d missing)",
        prestart_missing_note       = "Missing tracks! Use 'Edit Cup Tracks' to replace/remove them.",
        save_blocked_hint           = "ENTER / ESC: Back to Pre-Start",
        save_blocked_hint_pad       = "A / B: Back to Pre-Start",
        save_form_title             = "SAVE CUP TO FILE",
        save_summary_header         = "CHAMPIONSHIP RULES SUMMARY",
        save_summary_tracks         = "Tracks",
        save_fld_name               = "Cup Name",
        save_fld_filename           = "Cup File Name",
        save_fld_difficulty         = "Cup Difficulty",
        save_fld_obtain             = "Cup Unlock Conditions",
        save_fld_tries              = "Retry Attempts",
        save_val_tries_inf          = "Infinite",
        save_fld_qualify            = "Qualify Position",
        save_fld_unlock             = "Cup Completion Position",
        save_val_pos_any            = "%d (Any)",
        save_fld_type               = "Save Type",
        save_type_original          = "Original revolt cup",
        save_type_mod_custom        = "Mod custom cup save",
        save_btn_commit             = "Save Cup to the file",
        save_desc_name              = "Visible Cup name displayed in-game. Type on keyboard (Backspace deletes).",
        save_desc_filename_orig     = "Definition .txt filename in mods/splitscreen_championship_data/mod_cups/ (auto-syncs until edited).",
        save_desc_filename_mod      = "Definition .modcup filename in mods/splitscreen_championship_data/mod_cups/ (auto-syncs until edited).",
        save_desc_difficulty        = "Visible Cup difficulty on selection screen (affects CPU AI in original Championship).",
        save_desc_obtain            = "Unlock requirement for this cup (used in Championship progression).",
        save_desc_obtain_mod        = "Unlock requirement for this cup (used in Championship progression). Not used in this mod version.",
        save_desc_tries             = "Number of race restart attempts allowed in this cup (0-100).",
        save_desc_tries_mod         = "Number of race restart attempts allowed in this cup (Infinite or 0-100). Not used in this mod version.",
        save_desc_qualify           = "Minimum finish position to qualify per race (1-%d).",
        save_desc_qualify_mod       = "Minimum finish position to qualify per race (1-%d). Not used in this mod version.",
        save_desc_unlock            = "The minimum overall cup position to complete the cup (1-%d).",
        save_desc_type_original     = "This option will save CUP to file compatible with original RVGL cup file format",
        save_desc_type_mod_custom   = "This option allows for custom, more flexible cup saving format, not compatible with original cups",
        save_desc_commit_orig       = "Save the current cup setup into mods/splitscreen_championship_data/mod_cups/<file>.txt.",
        save_desc_commit_mod        = "Save the current cup setup into mods/splitscreen_championship_data/mod_cups/<file>.modcup.",
        save_err_empty_name         = "Cup Name cannot be empty.",
        save_err_empty_file         = "Cup File Name cannot be empty.",
        save_err_vanilla_name       = "Cannot use vanilla Cup Name ('Bronze/Silver/Gold/Platinum Cup').",
        save_err_vanilla_file       = "Cannot use vanilla Cup File Name ('bronze/silver/gold/platinum').",
        save_overwrite_title        = "CUP ALREADY EXISTS",
        save_overwrite_base_msg     = "Cup '%s' (%s.txt) already exists in mod_cups/. Overwrite?",
        save_overwrite_mod_msg      = "Cup '%s' (%s.modcup) already exists in mod_cups/. Overwrite?",
        save_overwrite_game_msg     = "A cup with this name or filename already exists in game cups/. Save anyway?",
        save_overwrite_cross_msg    = "A cup named '%s' already exists at %s. Save anyway into %s?",
        save_success_box_title      = "%s Saved!",
        save_success_box_hint       = "ENTER / ESC: Continue (closing in %ds)",
        save_success_box_hint_pad   = "A / B: Continue (closing in %ds)",
        save_failed_msg             = "Failed to write cup file '%s'!",
        cup_diff_0                  = "Unknown",
        cup_diff_1                  = "Easy",
        cup_diff_2                  = "Normal",
        cup_diff_3                  = "Hard",
        cup_diff_4                  = "Extreme",
        track_diff_unknown          = "Unknown",
        track_diff_easy             = "Easy",
        track_diff_medium           = "Medium",
        track_diff_hard             = "Hard",
        track_diff_extreme          = "Extreme",
        cup_obtain_m1               = "Never",
        cup_obtain_0                = "Always",
        cup_obtain_1                = "After Easy Cup",
        cup_obtain_2                = "After Normal Cup",
        cup_obtain_3                = "After Hard Cup",
        cup_obtain_4                = "After Extreme Cup",
        prestart_hint_save_form     = "UP/DOWN: Field | TYPE / L/R: Edit | ENTER: Next / Save | ESC: Cancel",
        prestart_hint_save_form_pad = "D-PAD U/D: Field | L/R: Change | A: Next / Save | B: Cancel",
        prestart_hint_save_over     = "LEFT/RIGHT: Choose | ENTER: Confirm | ESC: Back to Save Window",
        prestart_hint_save_over_pad = "D-PAD L/R: Choose | A: Confirm | B: Back to Save Window",
        add_new_track      = "+ Add new track / Randomize all",
        add_new_track_max  = "Max %d tracks / Randomize all",
        track_action_title = "TRACK #%d OPTIONS",
        act_change_map     = "Change map",
        act_change_laps    = "Change laps",
        act_move_map       = "Move map",
        act_duplicate_map  = "Duplicate map",
        act_remove_map     = "Remove map",
        act_locked_laps    = "(Locked: Forced Laps)",
        act_locked_last    = "(Locked: Last Track)",
        act_locked_max     = "(Locked: Max %d tracks)",
        act_locked_missing = "(Locked: Missing Track)",
        edit_map_title     = "CHANGE MAP",
        add_map_title      = "ADD NEW TRACK",
        edit_map_mirror             = "Mirrored",
        edit_map_reverse            = "Reversed",
        edit_map_sprint             = "SPRINT",
        edit_map_search_placeholder = "Type to filter tracks...",
        edit_map_no_match           = "No matching tracks",
        edit_map_random_hint        = "TAB to randomize map",
        edit_map_random_hint_pad    = "Y to randomize map",
        edit_laps_title    = "CHANGE LAPS",
        edit_laps_step     = "LEFT/RIGHT: +/-1  |  LSHIFT + L/R: +/-5",
        edit_laps_step_pad = "D-PAD L/R: +/-1  |  RT + L/R: +/-5",
        move_map_badge     = "MOVING",
        reset_title        = "RESET TO CUP DEFAULTS",
        reset_confirm_msg  = "Do you want to reset all Cup modifications to default?",
        val_cup_default    = "Cup Default",
        val_per_stage      = "Cup Default (Per Stage)",
        laps_forced_fmt    = "Forced %d",
        val_on             = "ON",
        val_off            = "OFF",
        val_na             = "N/A",
        cls_cup            = "Cup Classes",
        cls_players        = "Match Players Cars",
        cls_player_class   = "Match Players Class",
        cls_wildcard       = "Any Rating (Wildcard)",
        cls_any_car        = "Any Car",
        cls_rookie         = "Rookie",
        cls_amateur        = "Amateur",
        cls_advanced       = "Advanced",
        cls_semipro        = "Semi-Pro",
        cls_pro            = "Pro",
        cls_superpro       = "Super Pro",
        cls_clockwork      = "Clockwork Carnage",
        cls_missing_cars   = "(MISSING CARS)",
        pool_stock         = "Stock Only",
        pool_custom        = "Stock + Custom",
        pool_custom_forced   = "Stock + Custom (Forced)",
        cpu_pool_preview     = "CPU Pool (%d): ",
        player_pool_preview  = "Player Pool (%d): ",
        cpu_pool_class_one   = "%s class",
        cpu_pool_class_many  = "%s classes",
        cpu_pool_stock_tag   = "%s (Stock)",
        cpu_pool_all_classes = "All classes",
        skins_stock          = "Stock Only",
        skins_custom       = "Use Custom Skins",
        badge_normal_dir   = "[NORMAL DIR]",
        note_normal_dir    = "Note: Mirrored/Reversed tracks run in Normal due to LUA limits.",
        -- Update hint text to reflect Esc / B returning to Difficulty/Setup (dynamic keyboard vs gamepad)
        prestart_hint                  = "UP/DOWN: Select | LEFT/RIGHT: Change | ENTER: Next | ESC: Back to Setup",
        prestart_hint_pad              = "D-PAD U/D: Select | L/R: Change | A: Next | B/START: Back",
        prestart_hint_fast             = "UP/DOWN: Select | L/R: Change (SHIFT +/-5) | ENTER: Next | ESC: Back",
        prestart_hint_fast_pad         = "D-PAD U/D: Select | L/R: Change (RT +/-5) | A: Next | B/START: Back",
        prestart_hint_actions          = "LEFT/RIGHT: Choose Button | ENTER: Open | UP/DOWN: Rules/Start | ESC: Back",
        prestart_hint_actions_pad      = "D-PAD L/R: Button | A: Open | U/D: Rules/Start | B/START: Back",
        prestart_hint_start_scroll     = "LEFT/RIGHT: Scroll Tracks | ENTER: Start Championship | UP: Buttons | ESC: Back",
        prestart_hint_start_scroll_pad = "D-PAD L/R: Scroll Tracks | A: Start Championship | UP: Buttons | B: Back",
        prestart_hint_left_tracks      = "UP/DOWN: Select Track | ENTER: Edit / Add | ESC: Back to Rules",
        prestart_hint_left_tracks_pad  = "D-PAD U/D: Select Track | A: Edit / Add | B/START: Back to Rules",
        prestart_hint_left_add         = "UP/DOWN: Select Track | ENTER: Add Track | TAB: Randomize All | ESC: Back",
        prestart_hint_left_add_pad     = "D-PAD U/D: Select Track | A: Add Track | Y: Randomize All | B: Back",
        prestart_hint_track_action     = "UP/DOWN: Option | ENTER: Confirm | ESC: Back to Tracks",
        prestart_hint_track_action_pad = "D-PAD U/D: Option | A: Confirm | B/START: Back to Tracks",
        prestart_hint_edit_map           = "L/R: Map | U/D: Mir/Rev | SPACE/TAB: Random | TYPE: Filter | ENTER: OK | ESC: Back",
        prestart_hint_edit_map_pad       = "D-PAD L/R: Map | U/D: Mirror/Rev | Y: Random | A: Accept | B: Back",
        prestart_hint_edit_map_clear     = "L/R: Map | U/D: Mir/Rev | TAB: Random | BS/ESC: Clear Filter | ENTER: OK",
        prestart_hint_edit_map_clear_pad = "D-PAD L/R: Map | U/D: Mirror/Rev | Y: Random | B: Clear Filter | A: Accept",
        prestart_hint_edit_laps        = "LEFT/RIGHT: +/-1 (SHIFT +/-5) | ENTER: Accept | ESC: Back",
        prestart_hint_edit_laps_pad    = "D-PAD L/R: +/-1 (RT +/-5) | A: Accept | B: Back",
        prestart_hint_move_map         = "UP/DOWN: Move Track Position | ENTER: Accept | ESC: Cancel",
        prestart_hint_move_map_pad     = "D-PAD U/D: Move Track Position | A: Accept | B: Cancel",
        prestart_hint_confirm_reset    = "LEFT/RIGHT: Choose | ENTER: Confirm | ESC: Cancel",
        prestart_hint_confirm_reset_pad = "D-PAD L/R: Choose | A: Confirm | B: Cancel",
        wait_cpus_prompt       = "Press ENTER to finish CPUs & view Cup Standings",
        wait_cpus_prompt_pad   = "Press A to finish CPUs & view Cup Standings",
        wait_all_prompt        = "All racers finished! Press ENTER for Cup Standings",
        wait_all_prompt_pad    = "All racers finished! Press A for Cup Standings",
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
        prompt_award               = "Press ENTER to award points",
        prompt_award_pad           = "Press A to award points",
        prompt_tallying            = "Awarding points... (Press ENTER to finish)",
        prompt_tallying_pad        = "Awarding points... (Press A to finish)",
        prompt_next_track          = "Press ENTER for Next Track: %s",
        prompt_next_track_pad      = "Press A for Next Track: %s",
        prompt_to_podium           = "Press ENTER for Final Podium",
        prompt_to_podium_pad       = "Press A for Final Podium",
        loading_next_track         = "NEXT TRACK: %s",
        loading_podium             = "PREPARING FINAL PODIUM...",
        podium_quit_caption        = "Proceed to Podium Ceremony?",
        podium_title               = "CHAMPIONSHIP COMPLETE!",
        podium_standings           = "FINAL CHAMPIONSHIP STANDINGS",
        podium_race_summary        = "ALL RACES SUMMARY",
        podium_standings_next_hint     = "ENTER: All Races Summary  |  S: Save CSV  |  ESC: Main Menu",
        podium_standings_next_hint_pad = "Press A for All Races Summary  |  B / START: Main Menu",
        csv_export_title               = "SAVE CUP RESULTS TO CSV",
        csv_export_field_label         = "File Name:",
        csv_export_path_preview        = "Path: %s",
        csv_export_overwrite_warn      = "File already exists - ENTER will overwrite",
        csv_export_empty_err           = "Enter a file name first",
        csv_export_write_err           = "Failed to write cup result files!",
        csv_export_edit_hint           = "Type to edit  |  ENTER: Save  |  ESC: Cancel",
        csv_export_saved_title         = "Cup Results Saved!",
        csv_export_already_title       = "Cup Results Already Saved",
        csv_export_saved_hint          = "ENTER / ESC: Continue (closing in %ds)",
        csv_export_saved_hint_pad      = "A / B: Continue (closing in %ds)",
        summary_skip_cell          = "SKIP",
        summary_scroll_rows        = "UP/DOWN: Cars (%d-%d / %d)",
        summary_scroll_rows_pad    = "D-PAD UP/DOWN: Cars (%d-%d / %d)",
        summary_scroll_cols        = "LEFT/RIGHT: Tracks (%d-%d / %d)",
        summary_scroll_cols_pad    = "D-PAD LEFT/RIGHT: Tracks (%d-%d / %d)",
        podium_champion    = "CHAMPION: %s",
        podium_cup_done       = "%s Cup finished!",
        podium_cup_done_plain = "%s finished!",
        podium_place_3rd   = "3rd place",
        podium_place_2nd   = "2nd place",
        podium_place_1st   = "1st place",
        podium_congrats    = "Congratulations!",
        podium_winner_line = "You are the winner!",
        podium_other_med   = "Great podium finish!",
        podium_better_sub  = "Better luck next time!",
        podium_better_all  = "Better luck next time!",
        podium_skip_hint       = "Press ENTER to continue",
        podium_skip_hint_pad   = "Press A to continue",
        podium_hint            = "ENTER: Main Menu  |  S: Save CSV",
        podium_hint_pad        = "Press A to return to Main Menu",
        podium_hint_scroll     = "UP/DOWN: Scroll (%d-%d / %d) | ENTER: Main Menu",
        podium_hint_scroll_pad = "D-PAD UP/DOWN: Scroll (%d-%d / %d) | A: Main Menu",
        scroll_hint            = "UP/DOWN: Scroll (%d-%d / %d)",
        scroll_hint_pad        = "D-PAD UP/DOWN: Scroll (%d-%d / %d)",
        ordinal_style      = "en",
        place_1st          = "1ST",
        place_2nd          = "2ND",
        place_3rd          = "3RD",
        pts_short          = "pts",
        wins_short         = "wins",
        laps_short         = "%dL",
        cars_total_fmt     = "%d (%d CPU)",
        cars_default_fmt   = "%d (%d CPU, Cup Default)",
        scheme_cup         = "Cup Default",
        scheme_cup_named   = "Cup Default (%s)",
        scheme_classic     = "Classic Re-Volt",
        scheme_extended    = "Extended 12-Car",
        scheme_extended_20 = "Extended 20-Car",
        scheme_full_30     = "Full Grid 30",
    },
}

-- Extract ordered Lua string.format specifier families (ignoring escaped '%%')
function Locale.extract_format_specs(tmpl)
    local specs = {}
    local i = 1
    local len = #tmpl
    while i <= len do
        local p = tmpl:find("%%", i)
        if not p then break end
        if p == len then
            return nil, "trailing unescaped '%'"
        end
        if tmpl:sub(p + 1, p + 1) == "%" then
            i = p + 2
        else
            local s, e, conv = tmpl:find("%%([%-%+ #0]*%d*%.?%d*[cdiouxXeEfgGaAqsp])", p)
            if not s or s ~= p then
                return nil, "invalid format specifier near '" .. tmpl:sub(p, math.min(len, p + 6)) .. "'"
            end
            local kind = conv:sub(-1)
            if kind == "d" or kind == "i" or kind == "u" or kind == "o" or kind == "x" or kind == "X" or kind == "c" then
                specs[#specs + 1] = "int"
            elseif kind == "f" or kind == "e" or kind == "E" or kind == "g" or kind == "G" or kind == "a" or kind == "A" then
                specs[#specs + 1] = "num"
            else
                specs[#specs + 1] = kind
            end
            i = e + 1
        end
    end
    return specs, nil
end

function Locale.validate_value_format(en_tmpl, val)
    local en_specs = Locale.extract_format_specs(en_tmpl)
    if not en_specs or #en_specs == 0 then
        return true, nil
    end
    local val_specs, err = Locale.extract_format_specs(val)
    if err then
        return false, err
    end
    if #val_specs ~= #en_specs then
        return false, string.format("expected %d format placeholder(s), got %d", #en_specs, #val_specs)
    end
    for idx = 1, #en_specs do
        if val_specs[idx] ~= en_specs[idx] then
            return false, string.format("placeholder #%d type mismatch (expected %s, got %s)", idx, en_specs[idx], val_specs[idx])
        end
    end
    return true, nil
end

-- Map RVGL's ml.get_game_language() display name (e.g. "Polski", "Français")
-- to RVGL's GAMEDIR/strings/<stem>.txt filename stem (e.g. "polish", "french").
-- Called lazily ONLY when a non-English language is active.
function Locale.resolve_language_stem(lang)
    if not lang or lang == "" then return nil end

    if Locale.strings_stem_cache == nil then
        local cache = {}
        local files = ml.list_files and ml.list_files("strings") or nil
        if files and ml.read_file then
            for _, fname in ipairs(files) do
                if type(fname) == "string" and #fname > 4 and fname:sub(-4):lower() == ".txt" then
                    local stem = fname:sub(1, -5)
                    local content = ml.read_file("strings/" .. fname)
                    if content and content ~= "" then
                        local head = content:sub(1, 256)
                        if head:sub(1, 3) == "\239\187\191" then
                            head = head:sub(4)
                        end
                        local display = head:match("\\LN([^\\\r\n]+)")
                        if display then
                            display = trim(display)
                            if display ~= "" then
                                cache[display] = stem
                                cache[display:lower()] = stem
                                cache[sprite_safe(display):lower()] = stem
                            end
                        end
                    end
                    local stem_low = stem:lower()
                    if not cache[stem_low] then
                        cache[stem_low] = stem
                    end
                end
            end
        end
        Locale.strings_stem_cache = cache
    end

    local lang_low = lang:lower()
    local lang_ascii = sprite_safe(lang):lower()
    local cache = Locale.strings_stem_cache
    return cache[lang]
        or cache[lang_low]
        or cache[lang_ascii]
        or Locale.KNOWN_RVGL_STEMS[lang_low]
        or Locale.KNOWN_RVGL_STEMS[lang_ascii]
end

-- Locate ONLY the single language file matching the active RVGL language.
-- Primary: cc_mod_<strings_stem>.txt (matches GAMEDIR/strings/<name>.txt, e.g. cc_mod_polish.txt).
-- Secondary fallback: cc_mod_<display_name>.txt (e.g. cc_mod_polski.txt).
function Locale.find_language_file(lang)
    local stem = Locale.resolve_language_stem(lang)
    local candidates = {}
    local seen = {}
    local function add_candidate(name)
        if not name or name == "" then return end
        local fname = Locale.PREFIX .. name .. Locale.EXT
        if not seen[fname] then
            seen[fname] = true
            candidates[#candidates + 1] = fname
        end
    end

    if stem and stem ~= "" then
        add_candidate(stem:lower())
        add_candidate(stem)
    end
    add_candidate(lang:lower())
    add_candidate(lang)
    add_candidate(sprite_safe(lang):lower())

    if ml.file_exists then
        for _, fname in ipairs(candidates) do
            local rel = LANGUAGE_STRINGS_REL .. "/" .. fname
            if ml.file_exists(rel) then
                return rel, stem
            end
        end
    end

    -- Case-insensitive fallback scan (useful on case-sensitive filesystems)
    local dir_files = ml.list_files and ml.list_files(LANGUAGE_STRINGS_REL) or nil
    if dir_files then
        local by_lower = {}
        for _, actual in ipairs(dir_files) do
            if type(actual) == "string" and actual:sub(1, 1) ~= "_" then
                by_lower[actual:lower()] = actual
            end
        end
        for _, fname in ipairs(candidates) do
            local matched = by_lower[fname:lower()]
            if matched then
                return LANGUAGE_STRINGS_REL .. "/" .. matched, stem
            end
        end
    end

    return nil, stem
end

function Locale.load_language_file(lang)
    local rel_path, stem = Locale.find_language_file(lang)
    if not rel_path then
        local expected = Locale.PREFIX .. tostring((stem and stem:lower()) or sprite_safe(lang):lower()) .. Locale.EXT
        log_info(string.format("Locale: No external file for '%s' (expected '%s/%s'); using built-in English.",
            tostring(lang), LANGUAGE_STRINGS_REL, expected))
        return nil, nil
    end

    local content, truncated = ml.read_file and ml.read_file(rel_path) or nil
    if not content then
        log_info(string.format("WARNING: Locale failed to read '%s'; falling back to built-in English.", rel_path))
        return nil, nil
    end
    if truncated then
        log_info(string.format("WARNING: Locale file '%s' was truncated by RVGL Modloader! Trailing keys will fall back to English.", rel_path))
    end

    if content:sub(1, 3) == "\239\187\191" then
        content = content:sub(4)
    end
    content = content:gsub("\r\n", "\n"):gsub("\r", "\n")

    local en = STRINGS.English
    local dict = {}
    local loaded_count = 0
    local bad_fmt_count = 0
    local unknown_keys = {}
    local unknown_seen = {}
    local line_no = 0

    for raw_line in (content .. "\n"):gmatch("([^\n]*)\n") do
        line_no = line_no + 1
        local stripped = trim(raw_line)
        if stripped ~= ""
            and stripped:sub(1, 1) ~= "#"
            and stripped:sub(1, 1) ~= ";"
            and stripped:sub(1, 2) ~= "--"
        then
            local eq_pos = raw_line:find("=", 1, true)
            if not eq_pos then
                log_info(string.format("WARNING: %s:%d missing '=' separator; line skipped.", rel_path, line_no))
            else
                local key = trim(raw_line:sub(1, eq_pos - 1))
                local val = trim(raw_line:sub(eq_pos + 1))
                -- Optional surrounding "..." quotes preserve intentional leading/trailing whitespace
                if #val >= 2 and val:sub(1, 1) == '"' and val:sub(-1) == '"' then
                    val = val:sub(2, -2)
                end

                if key ~= "" then
                    local en_val = en[key]
                    if en_val == nil then
                        if not unknown_seen[key] then
                            unknown_seen[key] = true
                            unknown_keys[#unknown_keys + 1] = key
                        end
                    else
                        local fmt_ok, fmt_err = Locale.validate_value_format(en_val, val)
                        if not fmt_ok then
                            bad_fmt_count = bad_fmt_count + 1
                            log_info(string.format("WARNING: %s:%d key '%s' rejected (%s); falling back to English.",
                                rel_path, line_no, key, tostring(fmt_err)))
                        else
                            if dict[key] == nil then
                                loaded_count = loaded_count + 1
                            end
                            dict[key] = val
                        end
                    end
                end
            end
        end
    end

    local en_total = 0
    local missing_keys = {}
    for k in pairs(en) do
        en_total = en_total + 1
        if dict[k] == nil then
            missing_keys[#missing_keys + 1] = k
        end
    end

    local extra_notes = {}
    if #missing_keys > 0 then
        extra_notes[#extra_notes + 1] = string.format("%d missing -> English fallback", #missing_keys)
    end
    if bad_fmt_count > 0 then
        extra_notes[#extra_notes + 1] = string.format("%d invalid format rejected", bad_fmt_count)
    end
    if #extra_notes > 0 then
        log_info(string.format("Locale: Loaded '%s' for '%s' (%d/%d keys; %s).",
            rel_path, tostring(lang), loaded_count, en_total, table.concat(extra_notes, ", ")))
    else
        log_info(string.format("Locale: Loaded '%s' for '%s' (%d/%d keys).",
            rel_path, tostring(lang), loaded_count, en_total))
    end

    if ml.is_dev_mode_enabled and ml.is_dev_mode_enabled() then
        if #missing_keys > 0 then
            table.sort(missing_keys)
            log_info(string.format("[DEV] Locale missing keys (%d) in '%s' (falling back to English):", #missing_keys, rel_path))
            for i = 1, #missing_keys, 10 do
                local chunk = {}
                for j = i, math.min(i + 9, #missing_keys) do
                    chunk[#chunk + 1] = missing_keys[j]
                end
                log_info("[DEV]   " .. table.concat(chunk, ", "))
            end
        end
        if #unknown_keys > 0 then
            table.sort(unknown_keys)
            log_info(string.format("[DEV] Locale unknown/stale keys (%d) in '%s': %s",
                #unknown_keys, rel_path, table.concat(unknown_keys, ", ")))
        end
    end

    return dict, rel_path
end

function Locale.ensure_loaded()
    local raw_lang = ml.get_game_language and ml.get_game_language() or nil
    if not raw_lang or raw_lang == "" then
        -- Transient startup before RVGL reports active language: use English without caching nil
        return nil
    end

    if raw_lang == Locale.loaded_lang then
        return Locale.loaded_dict
    end

    -- Language changed (or first lookup): unload previous custom dictionary immediately
    Locale.loaded_lang = raw_lang
    Locale.loaded_dict = nil
    Locale.loaded_file = nil
    Locale.warned_fmt_keys = {}

    if raw_lang:lower() == "english" then
        -- Hardcoded English default: zero file I/O
        return nil
    end

    local dict, rel_path = Locale.load_language_file(raw_lang)
    Locale.loaded_dict = dict
    Locale.loaded_file = rel_path
    return dict
end

function Locale.t(key, ...)
    local dict = Locale.ensure_loaded()
    local en   = STRINGS.English
    local tmpl = nil
    local from_custom = false
    if last_input_mode == "gamepad" then
        local pad_key = key .. "_pad"
        if dict and dict[pad_key] ~= nil then
            tmpl = dict[pad_key]
            from_custom = true
        elseif en[pad_key] ~= nil then
            tmpl = en[pad_key]
        end
    end
    if tmpl == nil then
        if dict and dict[key] ~= nil then
            tmpl = dict[key]
            from_custom = true
        else
            tmpl = en[key] or key
        end
    end
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, tmpl, ...)
        if ok then
            return formatted
        end
        if from_custom then
            local warn_id = tostring(Locale.loaded_lang or "") .. ":" .. tostring(key)
            if not Locale.warned_fmt_keys[warn_id] then
                Locale.warned_fmt_keys[warn_id] = true
                log_info(string.format("WARNING: Locale runtime format error for key '%s' in '%s' (%s); falling back to English.",
                    tostring(key), tostring(Locale.loaded_file or Locale.loaded_lang), tostring(formatted)))
            end
            local en_tmpl = (last_input_mode == "gamepad" and en[key .. "_pad"]) or en[key] or key
            local ok_en, formatted_en = pcall(string.format, en_tmpl, ...)
            if ok_en then
                return formatted_en
            end
        end
        return tmpl
    end
    return tmpl
end

function Locale.ts(key, ...)
    return sprite_safe(Locale.t(key, ...))
end

-- ################################################################################################################################ --
-- MODULE 2: CUP PARSER & VALIDATION
-- ################################################################################################################################ --

-- Forward declaration (initialized in Module 5; referenced by CupParser exporters)
local CustomCpuClasses

local CupParser = {
    level_meta_cache    = {}, -- [level_id] = { difficulty, len_normal, len_reversed, rev_checked }
    track_catalog_count = -1,
    track_catalog       = {},
}

-- Cached per-level difficulty and track length lookup (avoids per-frame .pan file I/O)
function CupParser.get_level_meta(level_id, need_reversed)
    if level_id == nil or level_id < 0 then return nil end
    local entry = CupParser.level_meta_cache[level_id]
    if not entry then
        local diff = (ml.get_level_difficulty and ml.get_level_difficulty(level_id)) or -1
        local raw_len = (ml.get_level_length and ml.get_level_length(level_id, false)) or nil
        local len_n = (type(raw_len) == "number" and raw_len > 0) and math.floor(raw_len + 0.5) or nil
        entry = {
            difficulty   = diff,
            len_normal   = len_n,
            len_reversed = nil,
            rev_checked  = false,
        }
        CupParser.level_meta_cache[level_id] = entry
    end
    if need_reversed and not entry.rev_checked then
        entry.rev_checked = true
        local raw_r = (ml.get_level_length and ml.get_level_length(level_id, true)) or nil
        if type(raw_r) == "number" and raw_r > 0 then
            entry.len_reversed = math.floor(raw_r + 0.5)
        end
    end
    return entry
end

function CupParser.clone_stages(stages)
    local out = {}
    if not stages then return out end
    for i = 1, #stages do
        local st = stages[i]
        out[i] = {
            level_id = st.level_id,
            name     = st.name,
            folder   = st.folder,
            laps     = st.laps,
            mirrored = (st.mirrored == true),
            reversed = (st.reversed == true),
            missing  = (st.missing == true),
        }
    end
    return out
end

function CupParser.is_stage_missing(st)
    if not st then return true end
    return (st.missing == true) or (st.level_id == nil) or (st.level_id < 0)
end

function CupParser.count_missing_stages(cup)
    local count = 0
    local names = {}
    local seen  = {}
    local stages = (cup and cup.stages) or {}
    for i = 1, #stages do
        local st = stages[i]
        if CupParser.is_stage_missing(st) then
            count = count + 1
            local lbl = tostring(st and (st.folder or st.name) or ("Stage " .. tostring(i)))
            local key = string.lower(lbl)
            if not seen[key] then
                seen[key] = true
                names[#names + 1] = lbl
            end
        end
    end
    return count, names
end

function CupParser.recompute_missing_state(cup)
    if not cup then return 0 end
    local count, names = CupParser.count_missing_stages(cup)
    cup.missing_tracks = names
    cup.valid = (#(cup.stages or {}) > 0) and (count == 0)
    return count
end

function CupParser.format_missing_names(names, max_show)
    if not names or #names == 0 then return "" end
    local cap = max_show or 6
    if #names <= cap then
        return table.concat(names, ", ")
    end
    local shown = {}
    for i = 1, cap do
        shown[i] = names[i]
    end
    return table.concat(shown, ", ") .. string.format(" (+%d)", #names - cap)
end

function CupParser.stages_equal(a, b)
    if a == b then return true end
    if not a or not b or #a ~= #b then return false end
    for i = 1, #a do
        local sa, sb = a[i], b[i]
        if sa.level_id ~= sb.level_id
            or (sa.missing == true) ~= (sb.missing == true)
            or string.lower(sa.folder or "") ~= string.lower(sb.folder or "")
            or sa.laps ~= sb.laps
            or (sa.mirrored == true) ~= (sb.mirrored == true)
            or (sa.reversed == true) ~= (sb.reversed == true) then
            return false
        end
    end
    return true
end

function CupParser.recompute_special_dir(cup)
    if not cup then return false end
    local special = false
    for _, st in ipairs(cup.stages or {}) do
        if st.mirrored or st.reversed then
            special = true
            break
        end
    end
    cup.has_special_dir = special
    return special
end

-- Checks whether a track has valid RVGL reversed-mode files (levels/<folder>/reversed/*.pan, *.fan, *.taz,
-- plus reversed .inf / ENDPOSREV for Sprint tracks, and valid ml.get_level_length(lid, true)). Cached per catalog entry.
function CupParser.can_level_reverse(entry)
    if not entry then return false end
    if entry.can_reverse ~= nil then
        return entry.can_reverse
    end
    local folder = entry.folder
    if not folder or folder == "" then
        entry.can_reverse = false
        return false
    end

    local rev_dir = "levels/" .. folder .. "/reversed"
    local files = ml.list_files and ml.list_files(rev_dir) or nil
    if not files or #files == 0 then
        entry.can_reverse = false
        return false
    end

    local lower_files = {}
    for _, fname in ipairs(files) do
        lower_files[string.lower(fname)] = true
    end

    local key = string.lower(folder)
    if not (lower_files[key .. ".pan"] and lower_files[key .. ".fan"] and lower_files[key .. ".taz"]) then
        entry.can_reverse = false
        return false
    end

    -- Sprint tracks (type 4) also require reversed start/end definitions (reversed/<folder>.inf or ENDPOSREV in main .inf)
    if entry.level_type == 4 and not lower_files[key .. ".inf"] then
        local has_endposrev = false
        local main_inf_path = "levels/" .. folder .. "/" .. folder .. ".inf"
        if ml.file_exists and ml.file_exists(main_inf_path) and ml.read_file then
            local content = ml.read_file(main_inf_path)
            if content and content:upper():find("ENDPOSREV", 1, true) then
                has_endposrev = true
            end
        end
        if not has_endposrev then
            entry.can_reverse = false
            return false
        end
    end

    -- Cross-check RVGL's native reversed .pan track length loader when available
    if ml.get_level_length and entry.level_id ~= nil then
        local rev_len = ml.get_level_length(entry.level_id, true)
        if not rev_len or rev_len <= 0 then
            entry.can_reverse = false
            return false
        end
    end

    entry.can_reverse = true
    return true
end

-- All installed Normal (0) and Sprint (4) race tracks (stock + custom, including locked), in RVGL's native level order
function CupParser.get_selectable_tracks()
    local total = ml.get_total_levels_count and (ml.get_total_levels_count() or 0) or 0
    if CupParser.track_catalog_count == total and #CupParser.track_catalog > 0 then
        return CupParser.track_catalog
    end
    local list = {}
    for lid = 0, total - 1 do
        local ltype = ml.get_level_type and ml.get_level_type(lid) or 0
        if ltype == 0 or ltype == 4 then
            local lname = ml.get_level_name and ml.get_level_name(lid) or nil
            local lfold = ml.get_level_folder and ml.get_level_folder(lid) or nil
            if lname and lname ~= "" and lfold and lfold ~= "" then
                list[#list + 1] = {
                    level_id   = lid,
                    name       = lname,
                    folder     = lfold,
                    level_type = ltype,
                }
            end
        end
    end
    CupParser.track_catalog_count = total
    CupParser.track_catalog       = list
    return list
end

-- Filters selectable tracks by space-separated words anywhere in Track Name (same rules as Cup Selector)
function CupParser.filter_selectable_tracks(all_tracks, search_text)
    local out = {}
    local words = {}
    for w in string.lower(trim(search_text or "")):gmatch("%S+") do
        words[#words + 1] = w
    end

    if #words == 0 then
        for i = 1, #(all_tracks or {}) do
            out[i] = all_tracks[i]
        end
        return out
    end

    for _, entry in ipairs(all_tracks or {}) do
        local lname = string.lower(entry.name or "")
        local ok = true
        for _, w in ipairs(words) do
            if not lname:find(w, 1, true) then
                ok = false
                break
            end
        end
        if ok then
            out[#out + 1] = entry
        end
    end
    return out
end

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

    local folder_to_lid   = build_level_folder_map()
    local stages          = {}
    local missing_tracks  = {}
    local missing_seen    = {}
    local has_special_dir = false

    local function add_missing(label)
        local key = string.lower(tostring(label))
        if not missing_seen[key] then
            missing_seen[key] = true
            missing_tracks[#missing_tracks + 1] = tostring(label)
        end
    end

    local num_cars       = 8
    local points         = { 10, 6, 4, 3, 2, 1 }
    local classes        = get_vanilla_cup_classes(folder, name)
    local pickups        = true
    local cup_difficulty = 0
    local obtain         = 0
    local num_tries      = nil
    local qualify_pos    = nil
    local unlock_pos     = nil

    local lower_f = string.lower(folder)
    local lower_n = string.lower(trim(name))
    local vanilla_order = nil
    if lower_f == "bronze" or lower_n == "bronze cup" then
        vanilla_order = 1; cup_difficulty = 1
    elseif lower_f == "silver" or lower_n == "silver cup" then
        vanilla_order = 2; cup_difficulty = 2
    elseif lower_f == "gold" or lower_n == "gold cup" then
        vanilla_order = 3; cup_difficulty = 3
    elseif lower_f == "platinum" or lower_n == "platinum cup" then
        vanilla_order = 4; cup_difficulty = 4
    end
    local catalog = vanilla_order and "stock" or "game"

    local txt_path = find_cup_txt_path(folder)
    local raw_txt_stages = {}
    if txt_path then
        local content = ml.read_file(txt_path)
        if content and content ~= "" then
            content = content:gsub("\r\n", "\n")
            local order_seq = 0
            for raw_line in content:gmatch("[^\n]+") do
                local line = trim(raw_line:gsub(";.*$", ""))
                if line ~= "" then
                    local key, rest = line:match("^(%S+)%s+(.+)$")
                    if key and rest then
                        local k = string.lower(key)
                        if k == "difficulty" then
                            local n = tonumber(rest:match("%-?%d+"))
                            if n then cup_difficulty = clamp(math.floor(n), 0, 4) end
                        elseif k == "obtain" then
                            local n = tonumber(rest:match("%-?%d+"))
                            if n then obtain = clamp(math.floor(n), -1, 4) end
                        elseif k == "numcars" then
                            local n = tonumber(rest:match("%-?%d+"))
                            if n and n >= 1 then num_cars = clamp(n, 1, MAX_TOTAL_CARS) end
                        elseif k == "numtries" then
                            local n = tonumber(rest:match("%-?%d+"))
                            if n then num_tries = clamp(math.floor(n), 0, 100) end
                        elseif k == "qualifypos" then
                            local n = tonumber(rest:match("%-?%d+"))
                            if n then qualify_pos = clamp(math.floor(n), 1, 3) end
                        elseif k == "unlockpos" then
                            local n = tonumber(rest:match("%-?%d+"))
                            if n then unlock_pos = clamp(math.floor(n), 1, 3) end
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
                            -- Format: STAGE <idx> <track_folder|"track folder"> <laps> [mirrored] [reversed]
                            local s_idx_n, tf, laps_n, mir_b, rev_b = CupParser.parse_txt_stage_rest(rest)
                            if s_idx_n and tf then
                                order_seq = order_seq + 1
                                raw_txt_stages[#raw_txt_stages + 1] = {
                                    idx      = s_idx_n,
                                    seq      = order_seq,
                                    folder   = tf,
                                    laps     = laps_n,
                                    mirrored = mir_b,
                                    reversed = rev_b,
                                }
                            end
                        end
                    end
                end
            end
        end
    end

    if #raw_txt_stages > 0 then
        -- Prefer raw STAGE list from cups/<folder>.txt so missing tracks appear in their exact slots with raw folder names
        table.sort(raw_txt_stages, function(a, b)
            if a.idx ~= b.idx then return a.idx < b.idx end
            return a.seq < b.seq
        end)
        for _, rs in ipairs(raw_txt_stages) do
            local lid = folder_to_lid[string.lower(rs.folder)]
            if rs.mirrored or rs.reversed then has_special_dir = true end
            if not lid then
                add_missing(rs.folder)
                stages[#stages + 1] = {
                    level_id = -1,
                    name     = rs.folder,
                    folder   = rs.folder,
                    laps     = rs.laps,
                    mirrored = rs.mirrored,
                    reversed = rs.reversed,
                    missing  = true,
                }
            else
                local lname = ml.get_level_name(lid) or rs.folder
                local lfold = ml.get_level_folder(lid) or rs.folder
                stages[#stages + 1] = {
                    level_id = lid,
                    name     = lname,
                    folder   = lfold,
                    laps     = rs.laps,
                    mirrored = rs.mirrored,
                    reversed = rs.reversed,
                    missing  = false,
                }
            end
        end
    else
        -- Built-in vanilla cup (no .txt file): read stages from RVGL championship API
        for s = 0, count - 1 do
            local info = ml.get_championship_stage_info(cup_id, s)
            local lid  = info and info.level_id or nil
            local lname = lid and lid >= 0 and ml.get_level_name(lid) or nil
            local lfold = lid and lid >= 0 and ml.get_level_folder(lid) or nil
            local mirrored = (info and info.mirrored == true) or false
            local reversed = (info and info.reversed == true) or false
            local laps_n = clamp(tonumber(info and info.laps) or 3, 1, math.max(99, MAX_LAPS_OVERRIDE))
            if mirrored or reversed then has_special_dir = true end
            if not lid or lid < 0 or not lname or not lfold then
                local raw_lbl = "Stage " .. tostring(s + 1)
                add_missing(raw_lbl)
                stages[#stages + 1] = {
                    level_id = -1,
                    name     = raw_lbl,
                    folder   = raw_lbl,
                    laps     = laps_n,
                    mirrored = mirrored,
                    reversed = reversed,
                    missing  = true,
                }
            else
                stages[#stages + 1] = {
                    level_id = lid,
                    name     = lname,
                    folder   = lfold,
                    laps     = laps_n,
                    mirrored = mirrored,
                    reversed = reversed,
                    missing  = false,
                }
            end
        end
    end

    local valid = (#stages > 0) and (#missing_tracks == 0)

    return {
        cup_id          = cup_id,
        cup_key         = "native:" .. tostring(cup_id),
        source          = "native",
        catalog         = catalog,
        vanilla_order   = vanilla_order,
        source_path     = txt_path,
        name            = name,
        base_name       = name,
        folder          = folder,
        game_mode       = GameModes.DEFAULT,
        cup_difficulty  = cup_difficulty,
        obtain          = obtain,
        num_tries       = num_tries,
        qualify_pos     = qualify_pos,
        unlock_pos      = unlock_pos,
        stages          = stages,
        original_stages = CupParser.clone_stages(stages),
        num_cars                = num_cars,
        points                  = points,
        classes                 = classes,
        player_class_mode       = "ANY_CAR",
        custom_player_class_def = nil,
        pickups                 = pickups,
        has_special_dir         = has_special_dir,
        missing_tracks          = missing_tracks,
        valid                   = valid,
    }
end

-- Unified mod cup directory under mods/splitscreen_championship_data/ (stores both .txt and .modcup; 0 top-level locals)
CupParser.MOD_CUPS_SUBDIR        = DATA_DIR .. "/mod_cups"
CupParser.MOD_CUPS_REL           = "mods/" .. DATA_DIR .. "/mod_cups"
CupParser.DELETED_MARKER         = "; DELETED - safe to remove manually"
CupParser.DELETED_INDEX_FILENAME = "_DELETED_FILES.txt"
CupParser.MAX_ORIGINAL_STAGES    = 16 -- RVGL native STAGE 0..15
CupParser.MODCUP_FORMAT_VER      = 1

function CupParser.is_deleted_index_file(fname)
    return fname ~= nil and string.lower(fname) == string.lower(CupParser.DELETED_INDEX_FILENAME)
end

function CupParser.is_soft_deleted_content(content)
    if not content then return false end
    local s = content
    if s:sub(1, 3) == "\239\187\191" then
        s = s:sub(4)
    end
    local first_line = trim((s:gsub("\r\n", "\n"):match("^([^\n]*)")) or "")
    return string.lower(first_line):sub(1, 9) == "; deleted"
end

-- Rebuilds mods/splitscreen_championship_data/mod_cups/_DELETED_FILES.txt from live soft-deleted cup files.
-- Auto-prunes entries if the user manually removes files or overwrites a soft-deleted filename with a new cup.
function CupParser.refresh_deleted_index()
    local files = ml.list_files and ml.list_files(CupParser.MOD_CUPS_REL) or nil
    local index_rel_game = CupParser.MOD_CUPS_REL .. "/" .. CupParser.DELETED_INDEX_FILENAME
    local index_rel_mods = CupParser.MOD_CUPS_SUBDIR .. "/" .. CupParser.DELETED_INDEX_FILENAME
    local index_exists   = ml.file_exists and ml.file_exists(index_rel_game) or false

    local deleted = {}
    if files then
        for _, fname in ipairs(files) do
            if not CupParser.is_deleted_index_file(fname) then
                local is_cup_ext = (fname:match("%.[Tt][Xx][Tt]$") ~= nil) or (fname:match("%.[Mm][Oo][Dd][Cc][Uu][Pp]$") ~= nil)
                if is_cup_ext then
                    local content = ml.read_file and ml.read_file(CupParser.MOD_CUPS_REL .. "/" .. fname) or nil
                    if CupParser.is_soft_deleted_content(content) then
                        deleted[#deleted + 1] = fname
                    end
                end
            end
        end
    end

    if #deleted == 0 and not index_exists then
        return
    end

    table.sort(deleted, function(a, b) return string.lower(a) < string.lower(b) end)
    ml.create_dir(DATA_DIR)
    ml.create_dir(CupParser.MOD_CUPS_SUBDIR)

    local lines
    if #deleted > 0 then
        lines = {
            "; Soft-deleted cup files in this folder (safe to delete manually in Explorer):",
            "; (You can also delete this _DELETED_FILES.txt file once cleaned up.)",
            "",
        }
        for _, fname in ipairs(deleted) do
            lines[#lines + 1] = fname
        end
    else
        lines = {
            "; No soft-deleted cup files remain in this folder.",
            "; Safe to delete this _DELETED_FILES.txt file manually.",
        }
    end
    ml.write_file(index_rel_mods, table.concat(lines, "\n") .. "\n", false)
end

-- Soft-deletes a cup file inside mods/.../mod_cups/ by overwriting it with a clear marker comment
-- and updating mod_cups/_DELETED_FILES.txt so deleted files are easy to spot in Explorer.
function CupParser.soft_delete_mod_cup(cup)
    if not cup or not cup.source_path or cup.source_path == "" then
        return false
    end
    local pfx = "mods/"
    if string.lower(cup.source_path):sub(1, #pfx) ~= pfx then
        return false
    end
    local rel_under_mods = cup.source_path:sub(#pfx + 1)
    if rel_under_mods == "" then
        return false
    end
    local ok = ml.write_file(rel_under_mods, CupParser.DELETED_MARKER .. "\n", false)
    if ok then
        CupParser.refresh_deleted_index()
        log_info(string.format("Soft-deleted cup '%s' -> %s", tostring(cup.name or cup.folder), tostring(cup.source_path)))
    end
    return ok == true
end

CupParser.BUILTIN_POINT_TABLES = {
    CLASSIC      = { 10, 6, 4, 3, 2, 1 },
    EXTENDED_12  = { 15, 12, 10, 8, 6, 5, 4, 3, 2, 1 },
    EXTENDED_20  = { 25, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1 },
    FULL_GRID_30 = { 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1 },
}

CupParser.MODCUP_DIFFICULTY_MAP = {
    ["0"] = 0, ["unknown"] = 0,
    ["1"] = 1, ["easy"]    = 1,
    ["2"] = 2, ["normal"]  = 2,
    ["3"] = 3, ["hard"]    = 3,
    ["4"] = 4, ["extreme"] = 4,
}

CupParser.MODCUP_VALID_POINT_MODES = {
    CUP_DEFAULT  = true,
    CLASSIC      = true,
    EXTENDED_12  = true,
    EXTENDED_20  = true,
    FULL_GRID_30 = true,
    CUSTOM       = true,
}

CupParser.MODCUP_VALID_CLASS_MODES = {
    CUP_CLASSES        = true,
    MATCH_PLAYERS      = true,
    MATCH_PLAYER_CLASS = true,
    WILDCARD           = true,
    RATING_ROOKIE      = true,
    RATING_AMATEUR     = true,
    RATING_ADVANCED    = true,
    RATING_SEMIPRO     = true,
    RATING_PRO         = true,
    RATING_SUPERPRO    = true,
    RATING_CLOCKWORK   = true,
    CUSTOM             = true,
}

CupParser.MODCUP_VALID_PLAYER_CLASS_MODES = {
    ANY_CAR          = true,
    WILDCARD         = true,
    CUP_CLASSES      = true,
    RATING_ROOKIE    = true,
    RATING_AMATEUR   = true,
    RATING_ADVANCED  = true,
    RATING_SEMIPRO   = true,
    RATING_PRO       = true,
    RATING_SUPERPRO  = true,
    RATING_CLOCKWORK = true,
    CUSTOM           = true,
}

-- Parses RVGL .txt STAGE rest supporting both unquoted and "quoted track folder" names with spaces
function CupParser.parse_txt_stage_rest(rest)
    if not rest then return nil end
    local s_idx_str, after_idx = rest:match("^(%d+)%s+(.+)$")
    if not s_idx_str or not after_idx then return nil end
    local tf, tail
    local q_tf, q_tail = after_idx:match('^"([^"]+)"%s*(.*)$')
    if q_tf then
        tf = trim(q_tf)
        tail = q_tail or ""
    else
        local u_tf, u_tail = after_idx:match("^(%S+)%s*(.*)$")
        tf = u_tf and trim(u_tf) or ""
        tail = u_tail or ""
    end
    if tf == "" then return nil end
    local laps_str, mir_str, rev_str = tail:match("^(%S*)%s*(%S*)%s*(%S*)")
    local laps_n = clamp(tonumber(laps_str) or 3, 1, math.max(99, MAX_LAPS_OVERRIDE))
    local mir_l  = string.lower(mir_str or "")
    local rev_l  = string.lower(rev_str or "")
    local mir_b  = (mir_l == "true" or mir_l == "1" or mir_l == "yes")
    local rev_b  = (rev_l == "true" or rev_l == "1" or rev_l == "yes")
    return tonumber(s_idx_str) or 0, tf, laps_n, mir_b, rev_b
end

function CupParser.modcup_unquote(raw)
    local s = trim(raw or "")
    if #s >= 2 then
        local first, last = s:sub(1, 1), s:sub(-1, -1)
        if (first == '"' and last == '"') or (first == "'" and last == "'") then
            return s:sub(2, -2)
        end
    end
    return s
end

function CupParser.modcup_quote_if_needed(val)
    local s = tostring(val or ""):gsub("[\r\n]", " "):gsub('"', "'")
    if s == "" then return '""' end
    local trimmed = trim(s)
    local needs_quote = (trimmed ~= s)
        or s:find(",", 1, true)
        or s:find("#", 1, true)
        or s:find(";", 1, true)
        or s:find("--", 1, true)
    if needs_quote then
        return '"' .. s .. '"'
    end
    return s
end

-- Splits a comma-separated string while respecting "double" and 'single' quotes (preserves spaces inside items)
function CupParser.modcup_split_csv(raw)
    local out = {}
    local cur = {}
    local quote_ch = nil
    local len = #(raw or "")
    for i = 1, len do
        local ch = raw:sub(i, i)
        if quote_ch then
            if ch == quote_ch then
                quote_ch = nil
            end
            cur[#cur + 1] = ch
        else
            if ch == '"' or ch == "'" then
                quote_ch = ch
                cur[#cur + 1] = ch
            elseif ch == "," then
                out[#out + 1] = table.concat(cur)
                cur = {}
            else
                cur[#cur + 1] = ch
            end
        end
    end
    out[#out + 1] = table.concat(cur)
    return out
end

function CupParser.modcup_strip_inline_comment(raw)
    local quote_ch = nil
    local len = #(raw or "")
    for i = 1, len do
        local ch = raw:sub(i, i)
        if quote_ch then
            if ch == quote_ch then quote_ch = nil end
        else
            if ch == '"' or ch == "'" then
                quote_ch = ch
            elseif ch == "#" or ch == ";" then
                return trim(raw:sub(1, i - 1))
            elseif ch == "-" and i < len and raw:sub(i + 1, i + 1) == "-" then
                return trim(raw:sub(1, i - 1))
            end
        end
    end
    return trim(raw or "")
end

function CupParser.modcup_parse_bool(raw)
    local v = string.lower(CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw)))
    if v == "true" or v == "1" or v == "on" or v == "yes" then
        return true, true
    elseif v == "false" or v == "0" or v == "off" or v == "no" then
        return false, true
    end
    return nil, false
end

CupParser.VANILLA_NAMES = {
    ["bronze cup"]   = true,
    ["silver cup"]   = true,
    ["gold cup"]     = true,
    ["platinum cup"] = true,
}

CupParser.VANILLA_FILES = {
    bronze   = true,
    silver   = true,
    gold     = true,
    platinum = true,
}

CupParser.DIFFICULTY_OPTIONS = {
    { id = 0, key = "cup_diff_0" },
    { id = 1, key = "cup_diff_1" },
    { id = 2, key = "cup_diff_2" },
    { id = 3, key = "cup_diff_3" },
    { id = 4, key = "cup_diff_4" },
}

CupParser.OBTAIN_OPTIONS = {
    { id = -1, key = "cup_obtain_m1" },
    { id = 0,  key = "cup_obtain_0" },
    { id = 1,  key = "cup_obtain_1" },
    { id = 2,  key = "cup_obtain_2" },
    { id = 3,  key = "cup_obtain_3" },
    { id = 4,  key = "cup_obtain_4" },
}

CupParser.EXPORTABLE_CLASS_MODES = {
    CUP_CLASSES     = true,
    MATCH_PLAYERS   = true,
    WILDCARD        = true,
    RATING_ROOKIE   = true,
    RATING_AMATEUR  = true,
    RATING_ADVANCED = true,
    RATING_SEMIPRO  = true,
    RATING_PRO      = true,
    RATING_SUPERPRO = true,
}

function CupParser.is_vanilla_name(name)
    local k = string.lower(trim(name or ""))
    return CupParser.VANILLA_NAMES[k] == true
end

function CupParser.is_vanilla_filename(fname)
    local k = string.lower(trim(fname or "")):gsub("%.modcup$", ""):gsub("%.txt$", "")
    return CupParser.VANILLA_FILES[k] == true
end

function CupParser.is_vanilla_cup(cup)
    if not cup then return false end
    return CupParser.is_vanilla_name(cup.base_name or cup.name)
        or CupParser.is_vanilla_filename(cup.folder)
end

-- Converts a Cup Name into a lowercase RVGL-friendly filename stem (spaces -> '_', invalid chars stripped)
function CupParser.name_to_filename(cup_name)
    local s = string.lower(trim(cup_name or ""))
    s = s:gsub("%s+", "_")
    s = s:gsub("[^a-z0-9_%-]", "")
    s = s:gsub("_+", "_")
    s = s:gsub("^[%_%-]+", ""):gsub("[%_%-]+$", "")
    if #s > 48 then
        s = s:sub(1, 48):gsub("[%_%-]+$", "")
    end
    return s
end

-- Parses an RVGL cup .txt file directly (supports cups/ and mods/.../mod_cups/)
function CupParser.parse_from_txt(full_rel_path, file_stem, opts)
    if not full_rel_path or not ml.file_exists(full_rel_path) then return nil end
    local content = ml.read_file(full_rel_path)
    if not content or trim(content) == "" or CupParser.is_soft_deleted_content(content) then return nil end

    if content:sub(1, 3) == "\239\187\191" then
        content = content:sub(4)
    end

    local folder_to_lid   = build_level_folder_map()
    local folder          = file_stem or (full_rel_path:match("([^/\\]+)%.[Tt][Xx][Tt]$") or "custom_cup")
    local name            = folder
    local cup_difficulty  = 0
    local obtain          = 0
    local num_cars        = 8
    local num_tries       = nil
    local qualify_pos     = nil
    local unlock_pos      = nil
    local points          = { 10, 6, 4, 3, 2, 1 }
    local classes         = nil
    local pickups         = true
    local raw_stages      = {}
    local missing_tracks  = {}
    local missing_seen    = {}
    local has_special_dir = false

    local function add_missing(label)
        local key = string.lower(tostring(label))
        if not missing_seen[key] then
            missing_seen[key] = true
            missing_tracks[#missing_tracks + 1] = tostring(label)
        end
    end

    content = content:gsub("\r\n", "\n")
    local order_seq = 0
    for raw_line in content:gmatch("[^\n]+") do
        local line = trim(raw_line:gsub(";.*$", ""))
        if line ~= "" then
            local key, rest = line:match("^(%S+)%s+(.+)$")
            if key and rest then
                local k = string.lower(key)
                if k == "name" then
                    local quoted = rest:match('^"(.*)"$')
                    local parsed_name = trim(quoted or rest)
                    if parsed_name ~= "" then name = parsed_name end
                elseif k == "difficulty" then
                    local n = tonumber(rest:match("%-?%d+"))
                    if n then cup_difficulty = clamp(math.floor(n), 0, 4) end
                elseif k == "obtain" then
                    local n = tonumber(rest:match("%-?%d+"))
                    if n then obtain = clamp(math.floor(n), -1, 4) end
                elseif k == "numcars" then
                    local n = tonumber(rest:match("%-?%d+"))
                    if n and n >= 1 then num_cars = clamp(math.floor(n), 1, MAX_TOTAL_CARS) end
                elseif k == "numtries" then
                    local n = tonumber(rest:match("%-?%d+"))
                    if n then num_tries = clamp(math.floor(n), 0, 100) end
                elseif k == "qualifypos" then
                    local n = tonumber(rest:match("%-?%d+"))
                    if n then qualify_pos = clamp(math.floor(n), 1, 3) end
                elseif k == "unlockpos" then
                    local n = tonumber(rest:match("%-?%d+"))
                    if n then unlock_pos = clamp(math.floor(n), 1, 3) end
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
                    local s_idx_n, tf, laps_n, mir_b, rev_b = CupParser.parse_txt_stage_rest(rest)
                    if s_idx_n and tf then
                        order_seq = order_seq + 1
                        raw_stages[#raw_stages + 1] = {
                            idx      = s_idx_n,
                            seq      = order_seq,
                            folder   = tf,
                            laps     = laps_n,
                            mirrored = mir_b,
                            reversed = rev_b,
                        }
                    end
                end
            end
        end
    end

    if opts and opts.require_stages and #raw_stages == 0 then
        return nil
    end

    table.sort(raw_stages, function(a, b)
        if a.idx ~= b.idx then return a.idx < b.idx end
        return a.seq < b.seq
    end)

    local stages = {}
    for _, rs in ipairs(raw_stages) do
        local lid = folder_to_lid[string.lower(rs.folder)]
        if rs.mirrored or rs.reversed then has_special_dir = true end
        if not lid then
            add_missing(rs.folder)
            stages[#stages + 1] = {
                level_id = -1,
                name     = rs.folder,
                folder   = rs.folder,
                laps     = rs.laps,
                mirrored = rs.mirrored,
                reversed = rs.reversed,
                missing  = true,
            }
        else
            local lname = ml.get_level_name(lid) or rs.folder
            local lfold = ml.get_level_folder(lid) or rs.folder
            stages[#stages + 1] = {
                level_id = lid,
                name     = lname,
                folder   = lfold,
                laps     = rs.laps,
                mirrored = rs.mirrored,
                reversed = rs.reversed,
                missing  = false,
            }
        end
    end

    local valid   = (#stages > 0) and (#missing_tracks == 0)
    local source  = (opts and opts.source)  or "mod_base"
    local catalog = (opts and opts.catalog) or "mod_base"
    local cup_key = (opts and opts.cup_key) or ("mod_base:" .. string.lower(folder))

    return {
        cup_id          = -1,
        cup_key         = cup_key,
        source          = source,
        catalog         = catalog,
        source_path     = full_rel_path,
        name            = name,
        base_name       = name,
        folder          = folder,
        game_mode       = GameModes.DEFAULT,
        cup_difficulty  = cup_difficulty,
        obtain          = obtain,
        num_tries       = num_tries,
        qualify_pos     = qualify_pos,
        unlock_pos      = unlock_pos,
        stages          = stages,
        original_stages = CupParser.clone_stages(stages),
        num_cars                = num_cars,
        points                  = points,
        classes                 = classes,
        player_class_mode       = "ANY_CAR",
        custom_player_class_def = nil,
        pickups                 = pickups,
        has_special_dir         = has_special_dir,
        missing_tracks          = missing_tracks,
        valid                   = valid,
    }
end

-- Parses a custom .modcup file from any cup directory (cups/ or mods/.../mod_cups/)
-- Single invalid field -> falls back to default + logs warning.
-- Corrupted / unparseable structure -> returns a visible error stub with parse_error = { line, reason }.
function CupParser.parse_from_modcup(full_rel_path, file_stem, opts)
    local folder  = file_stem or (full_rel_path and full_rel_path:match("([^/\\]+)%.[Mm][Oo][Dd][Cc][Uu][Pp]$")) or "custom_cup"
    local source  = (opts and opts.source)  or "mod_custom"
    local catalog = (opts and opts.catalog) or "mod_custom"
    local cup_key = (opts and opts.cup_key) or ("mod_custom:" .. string.lower(folder))

    local function make_error_cup(err_line, err_reason)
        log_info(string.format("ERROR parsing .modcup '%s' at line %d: %s",
            tostring(full_rel_path), tonumber(err_line) or 1, tostring(err_reason)))
        return {
            cup_id          = -1,
            cup_key         = cup_key,
            source          = source,
            catalog         = catalog,
            source_path     = full_rel_path,
            is_modcup       = true,
            name            = folder,
            base_name       = folder,
            folder          = folder,
            cup_difficulty  = 0,
            stages          = {},
            original_stages = {},
            num_cars        = 8,
            points          = { 10, 6, 4, 3, 2, 1 },
            classes         = nil,
            pickups         = true,
            has_special_dir = false,
            missing_tracks  = {},
            valid           = false,
            parse_error     = { line = tonumber(err_line) or 1, reason = tostring(err_reason or "Invalid syntax") },
        }
    end

    if not full_rel_path or not ml.file_exists(full_rel_path) then
        return nil
    end
    local content = ml.read_file(full_rel_path)
    if content and CupParser.is_soft_deleted_content(content) then
        return nil
    end
    if not content or trim(content) == "" then
        return make_error_cup(1, "File is empty or unreadable")
    end

    if content:sub(1, 3) == "\239\187\191" then
        content = content:sub(4)
    end
    content = content:gsub("\r\n", "\n"):gsub("\r", "\n")

    local name                 = folder
    local game_mode            = nil
    local cup_difficulty       = 0
    local obtain               = 0
    local num_cars             = 8
    local num_tries            = nil
    local qualify_pos          = nil
    local unlock_pos           = nil
    local pickups              = true
    local point_system_mode    = "CUP_DEFAULT"
    local player_class_mode    = "ANY_CAR"
    local cpu_class_mode       = "CUP_CLASSES"
    local classes              = nil
    local cpu_car_pool         = "custom"
    local cpu_custom_skins     = true
    local custom_points_name   = nil
    local custom_points_vals   = nil
    local custom_cls_name      = nil
    local custom_cls_entries   = {}
    local custom_cls_seen      = {}
    local custom_pcls_name     = nil
    local custom_pcls_entries  = {}
    local custom_pcls_seen     = {}
    local raw_stages           = {}
    local current_section      = nil
    local last_stages_sec_line = nil
    local any_non_comment      = false
    local line_no              = 0

    local function warn_line(lno, msg)
        log_info(string.format("WARNING [%s:%d]: %s (using default)", tostring(full_rel_path), lno, msg))
    end

    local function parse_stage_value(val, lno)
        local trimmed_val = trim(val or "")
        if trimmed_val == "" then
            return nil, "Stage is empty"
        end
        local parts = CupParser.modcup_split_csv(trimmed_val)
        local tf, laps_raw, mir_raw, rev_raw
        if #parts >= 2 then
            tf       = trim(CupParser.modcup_unquote(parts[1]))
            laps_raw = parts[2]
            mir_raw  = parts[3]
            rev_raw  = parts[4]
        else
            -- Single CSV item: could be just a track folder (with spaces!) OR hand-edited space-separated tokens
            local q_tf, q_tail = trimmed_val:match('^"([^"]+)"%s*(.*)$')
            if not q_tf then
                q_tf, q_tail = trimmed_val:match("^'([^']+)'%s*(.*)$")
            end
            if q_tf then
                tf = trim(q_tf)
                if q_tail and trim(q_tail) ~= "" then
                    laps_raw, mir_raw, rev_raw = trim(q_tail):match("^(%S*)%s*(%S*)%s*(%S*)")
                end
            else
                -- Check if trailing tokens are <laps> [mir] [rev] while keeping spaces inside folder name
                local tokens = {}
                for tok in trimmed_val:gmatch("%S+") do
                    tokens[#tokens + 1] = tok
                end
                local n_tok = #tokens
                local function is_bool_tok(t)
                    local lt = string.lower(t or "")
                    return lt == "true" or lt == "false" or lt == "yes" or lt == "no" or lt == "on" or lt == "off" or lt == "0" or lt == "1"
                end
                if n_tok >= 4 and is_bool_tok(tokens[n_tok]) and is_bool_tok(tokens[n_tok - 1]) and tonumber(tokens[n_tok - 2]) then
                    rev_raw  = tokens[n_tok]
                    mir_raw  = tokens[n_tok - 1]
                    laps_raw = tokens[n_tok - 2]
                    tf       = table.concat(tokens, " ", 1, n_tok - 3)
                elseif n_tok >= 3 and is_bool_tok(tokens[n_tok]) and tonumber(tokens[n_tok - 1]) then
                    mir_raw  = tokens[n_tok]
                    laps_raw = tokens[n_tok - 1]
                    tf       = table.concat(tokens, " ", 1, n_tok - 2)
                elseif n_tok >= 2 and tonumber(tokens[n_tok]) then
                    laps_raw = tokens[n_tok]
                    tf       = table.concat(tokens, " ", 1, n_tok - 1)
                else
                    tf = trimmed_val
                end
            end
        end

        if not tf or tf == "" then
            return nil, "Stage missing track folder"
        end

        local laps_n = 3
        if laps_raw and trim(laps_raw) ~= "" then
            local clean_l = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(laps_raw))
            local ln = tonumber(clean_l)
            if ln and ln >= 1 then
                laps_n = clamp(math.floor(ln), 1, math.max(99, MAX_LAPS_OVERRIDE))
                if math.floor(ln) > math.max(99, MAX_LAPS_OVERRIDE) then
                    warn_line(lno, "Stage laps out of range (" .. clean_l .. "), clamped to " .. tostring(laps_n))
                end
            else
                warn_line(lno, "Invalid stage laps '" .. tostring(clean_l) .. "'")
            end
        end

        local mir_b = false
        if mir_raw and trim(mir_raw) ~= "" then
            local bv, ok_b = CupParser.modcup_parse_bool(mir_raw)
            if ok_b then mir_b = bv
            else warn_line(lno, "Invalid stage mirrored flag '" .. trim(mir_raw) .. "'") end
        end

        local rev_b = false
        if rev_raw and trim(rev_raw) ~= "" then
            local bv, ok_b = CupParser.modcup_parse_bool(rev_raw)
            if ok_b then rev_b = bv
            else warn_line(lno, "Invalid stage reversed flag '" .. trim(rev_raw) .. "'") end
        end

        return {
            folder   = tf,
            laps     = laps_n,
            mirrored = mir_b,
            reversed = rev_b,
        }, nil
    end

    for raw_line in (content .. "\n"):gmatch("(.-)\n") do
        line_no = line_no + 1
        local line = trim(raw_line)
        if line ~= "" and line:sub(1, 1) ~= "#" and line:sub(1, 1) ~= ";" and line:sub(1, 2) ~= "--" then
            any_non_comment = true
            if line:sub(1, 1) == "[" then
                local sec_name, sec_tail = line:match("^%[%s*([^%]]-)%s*%](.*)$")
                local tail_t = sec_tail and trim(sec_tail) or ""
                local valid_tail = (tail_t == "" or tail_t:sub(1, 1) == "#" or tail_t:sub(1, 1) == ";" or tail_t:sub(1, 2) == "--")
                if not sec_name or trim(sec_name) == "" or not valid_tail then
                    return make_error_cup(line_no, "Malformed section header")
                end
                current_section = string.lower(trim(sec_name))
                if current_section == "stages" then
                    last_stages_sec_line = line_no
                end
            else
                if not current_section then
                    return make_error_cup(line_no, "Entry outside of any [Section]")
                end
                local raw_k, raw_v = line:match("^([^=]+)=(.*)$")
                if not raw_k then
                    return make_error_cup(line_no, "Expected 'Key = Value' syntax")
                end
                local k = string.lower(trim(raw_k))
                if k == "" then
                    return make_error_cup(line_no, "Empty key before '='")
                end

                if current_section == "cup" then
                    if k == "formatversion" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local ver = tonumber(clean_v)
                        if not ver or math.floor(ver) ~= ver or ver < 1 or ver > CupParser.MODCUP_FORMAT_VER then
                            return make_error_cup(line_no, "Unsupported FormatVersion '" .. tostring(clean_v) .. "'")
                        end
                    elseif k == "gamemode" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        if clean_v ~= "" then
                            local norm_gm = GameModes.normalize(clean_v)
                            if not norm_gm then
                                log_info(string.format("Ignoring .modcup '%s' at line %d: unsupported GameMode '%s'",
                                    tostring(full_rel_path), line_no, tostring(clean_v)))
                                return nil
                            end
                            game_mode = norm_gm
                        else
                            warn_line(line_no, "Empty GameMode")
                        end
                    elseif k == "name" then
                        local parsed_name = trim(CupParser.modcup_unquote(raw_v))
                        if parsed_name ~= "" then
                            name = parsed_name
                        else
                            warn_line(line_no, "Empty Cup Name")
                        end
                    elseif k == "difficulty" then
                        local clean_v = string.lower(CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v)))
                        local dv = CupParser.MODCUP_DIFFICULTY_MAP[clean_v]
                        if dv ~= nil then
                            cup_difficulty = dv
                        else
                            local dn = tonumber(clean_v)
                            if dn then
                                cup_difficulty = clamp(math.floor(dn), 0, 4)
                                warn_line(line_no, "Difficulty out of range (" .. clean_v .. "), clamped to " .. tostring(cup_difficulty))
                            else
                                warn_line(line_no, "Invalid Difficulty '" .. clean_v .. "'")
                            end
                        end
                    elseif k == "obtain" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local n = tonumber(clean_v)
                        if n then
                            local fl = math.floor(n)
                            obtain = clamp(fl, -1, 4)
                            if fl ~= obtain then
                                warn_line(line_no, "Obtain out of range (" .. clean_v .. "), clamped to " .. tostring(obtain))
                            end
                        else
                            warn_line(line_no, "Invalid Obtain '" .. clean_v .. "'")
                        end
                    elseif k == "numtries" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local lv = string.lower(clean_v)
                        if lv == "infinite" or lv == "unlimited" or lv == "inf" then
                            num_tries = -1
                        else
                            local n = tonumber(clean_v)
                            if n then
                                local fl = math.floor(n)
                                num_tries = clamp(fl, -1, 100)
                                if fl ~= num_tries then
                                    warn_line(line_no, "NumTries out of range (" .. clean_v .. "), clamped to " .. tostring(num_tries))
                                end
                            else
                                warn_line(line_no, "Invalid NumTries '" .. clean_v .. "'")
                            end
                        end
                    elseif k == "qualifypos" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local n = tonumber(clean_v)
                        if n then
                            local fl = math.floor(n)
                            qualify_pos = clamp(fl, 1, MAX_TOTAL_CARS)
                            if fl ~= qualify_pos then
                                warn_line(line_no, "QualifyPos out of range (" .. clean_v .. "), clamped to " .. tostring(qualify_pos))
                            end
                        else
                            warn_line(line_no, "Invalid QualifyPos '" .. clean_v .. "'")
                        end
                    elseif k == "unlockpos" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local n = tonumber(clean_v)
                        if n then
                            local fl = math.floor(n)
                            unlock_pos = clamp(fl, 1, MAX_TOTAL_CARS)
                            if fl ~= unlock_pos then
                                warn_line(line_no, "UnlockPos out of range (" .. clean_v .. "), clamped to " .. tostring(unlock_pos))
                            end
                        else
                            warn_line(line_no, "Invalid UnlockPos '" .. clean_v .. "'")
                        end
                    else
                        warn_line(line_no, "Unknown key '" .. k .. "' in [Cup]")
                    end
                elseif current_section == "rules" then
                    if k == "gamemode" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        if clean_v ~= "" then
                            local norm_gm = GameModes.normalize(clean_v)
                            if not norm_gm then
                                log_info(string.format("Ignoring .modcup '%s' at line %d: unsupported GameMode '%s'",
                                    tostring(full_rel_path), line_no, tostring(clean_v)))
                                return nil
                            end
                            game_mode = norm_gm
                        else
                            warn_line(line_no, "Empty GameMode")
                        end
                    elseif k == "numcars" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local n = tonumber(clean_v)
                        if n then
                            local fl = math.floor(n)
                            num_cars = clamp(fl, 2, MAX_TOTAL_CARS)
                            if fl ~= num_cars then
                                warn_line(line_no, "NumCars out of range (" .. clean_v .. "), clamped to " .. tostring(num_cars))
                            end
                        else
                            warn_line(line_no, "Invalid NumCars '" .. clean_v .. "'")
                        end
                    elseif k == "obtain" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local n = tonumber(clean_v)
                        if n then
                            local fl = math.floor(n)
                            obtain = clamp(fl, -1, 4)
                            if fl ~= obtain then
                                warn_line(line_no, "Obtain out of range (" .. clean_v .. "), clamped to " .. tostring(obtain))
                            end
                        else
                            warn_line(line_no, "Invalid Obtain '" .. clean_v .. "'")
                        end
                    elseif k == "numtries" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local lv = string.lower(clean_v)
                        if lv == "infinite" or lv == "unlimited" or lv == "inf" then
                            num_tries = -1
                        else
                            local n = tonumber(clean_v)
                            if n then
                                local fl = math.floor(n)
                                num_tries = clamp(fl, -1, 100)
                                if fl ~= num_tries then
                                    warn_line(line_no, "NumTries out of range (" .. clean_v .. "), clamped to " .. tostring(num_tries))
                                end
                            else
                                warn_line(line_no, "Invalid NumTries '" .. clean_v .. "'")
                            end
                        end
                    elseif k == "qualifypos" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local n = tonumber(clean_v)
                        if n then
                            local fl = math.floor(n)
                            qualify_pos = clamp(fl, 1, MAX_TOTAL_CARS)
                            if fl ~= qualify_pos then
                                warn_line(line_no, "QualifyPos out of range (" .. clean_v .. "), clamped to " .. tostring(qualify_pos))
                            end
                        else
                            warn_line(line_no, "Invalid QualifyPos '" .. clean_v .. "'")
                        end
                    elseif k == "unlockpos" then
                        local clean_v = CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v))
                        local n = tonumber(clean_v)
                        if n then
                            local fl = math.floor(n)
                            unlock_pos = clamp(fl, 1, MAX_TOTAL_CARS)
                            if fl ~= unlock_pos then
                                warn_line(line_no, "UnlockPos out of range (" .. clean_v .. "), clamped to " .. tostring(unlock_pos))
                            end
                        else
                            warn_line(line_no, "Invalid UnlockPos '" .. clean_v .. "'")
                        end
                    elseif k == "pickups" then
                        local bv, ok_b = CupParser.modcup_parse_bool(raw_v)
                        if ok_b then pickups = bv
                        else warn_line(line_no, "Invalid Pickups '" .. trim(raw_v) .. "'") end
                    elseif k == "pointsystem" then
                        local clean_v = string.upper(CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v)))
                        if CupParser.MODCUP_VALID_POINT_MODES[clean_v] then
                            point_system_mode = clean_v
                        else
                            warn_line(line_no, "Invalid PointSystem '" .. clean_v .. "'")
                        end
                    elseif k == "cpucarclass" then
                        local clean_v = string.upper(CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v)))
                        if CupParser.MODCUP_VALID_CLASS_MODES[clean_v] then
                            cpu_class_mode = clean_v
                        else
                            warn_line(line_no, "Invalid CpuCarClass '" .. clean_v .. "'")
                        end
                    elseif k == "playercarclass" then
                        local clean_v = string.upper(CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v)))
                        if CupParser.MODCUP_VALID_PLAYER_CLASS_MODES[clean_v] then
                            player_class_mode = (clean_v == "WILDCARD") and "ANY_CAR" or clean_v
                        else
                            warn_line(line_no, "Invalid PlayerCarClass '" .. clean_v .. "'")
                        end
                    elseif k == "classes" then
                        local clean_v = CupParser.modcup_strip_inline_comment(raw_v)
                        local list = parse_int_list(clean_v)
                        if #list >= 6 then
                            classes = {
                                math.max(0, list[1]), math.max(0, list[2]), math.max(0, list[3]),
                                math.max(0, list[4]), math.max(0, list[5]), math.max(0, list[6]),
                            }
                        else
                            warn_line(line_no, "Invalid Classes list '" .. clean_v .. "'")
                        end
                    elseif k == "cpucarpool" then
                        local clean_v = string.lower(CupParser.modcup_unquote(CupParser.modcup_strip_inline_comment(raw_v)))
                        if clean_v == "custom" or clean_v == "stock+custom" or clean_v == "true" or clean_v == "1" then
                            cpu_car_pool = "custom"
                        elseif clean_v == "stock" or clean_v == "stock_only" or clean_v == "false" or clean_v == "0" then
                            cpu_car_pool = "stock"
                        else
                            warn_line(line_no, "Invalid CpuCarPool '" .. clean_v .. "'")
                        end
                    elseif k == "cpucustomskins" then
                        local bv, ok_b = CupParser.modcup_parse_bool(raw_v)
                        if ok_b then cpu_custom_skins = bv
                        else warn_line(line_no, "Invalid CpuCustomSkins '" .. trim(raw_v) .. "'") end
                    else
                        warn_line(line_no, "Unknown key '" .. k .. "' in [Rules]")
                    end
                elseif current_section == "custompoints" then
                    if k == "name" then
                        local pn = trim(CupParser.modcup_unquote(raw_v))
                        if pn ~= "" then custom_points_name = pn end
                    elseif k == "points" then
                        local clean_v = CupParser.modcup_strip_inline_comment(raw_v)
                        local list = parse_int_list(clean_v)
                        if #list > 0 then
                            custom_points_vals = list
                        else
                            warn_line(line_no, "Invalid [CustomPoints] Points list '" .. clean_v .. "'")
                        end
                    else
                        warn_line(line_no, "Unknown key '" .. k .. "' in [CustomPoints]")
                    end
                elseif current_section == "customcpuclass" then
                    if k == "name" then
                        local cn = trim(CupParser.modcup_unquote(raw_v))
                        if cn ~= "" then custom_cls_name = cn end
                    elseif k == "entries" or k == "entry" then
                        local parts = CupParser.modcup_split_csv(raw_v)
                        for _, p in ipairs(parts) do
                            local item = trim(CupParser.modcup_unquote(p))
                            if item ~= "" then
                                local s_norm = item:gsub("\\", "/"):gsub("/+$", "")
                                local leaf = s_norm:match("([^/]+)$") or s_norm
                                local norm = string.lower(leaf)
                                if norm ~= "" and not custom_cls_seen[norm] then
                                    custom_cls_seen[norm] = true
                                    custom_cls_entries[#custom_cls_entries + 1] = norm
                                end
                            end
                        end
                    else
                        warn_line(line_no, "Unknown key '" .. k .. "' in [CustomCpuClass]")
                    end
                elseif current_section == "customplayerclass" then
                    if k == "name" then
                        local cn = trim(CupParser.modcup_unquote(raw_v))
                        if cn ~= "" then custom_pcls_name = cn end
                    elseif k == "entries" or k == "entry" then
                        local parts = CupParser.modcup_split_csv(raw_v)
                        for _, p in ipairs(parts) do
                            local item = trim(CupParser.modcup_unquote(p))
                            if item ~= "" then
                                local s_norm = item:gsub("\\", "/"):gsub("/+$", "")
                                local leaf = s_norm:match("([^/]+)$") or s_norm
                                local norm = string.lower(leaf)
                                if norm ~= "" and not custom_pcls_seen[norm] then
                                    custom_pcls_seen[norm] = true
                                    custom_pcls_entries[#custom_pcls_entries + 1] = norm
                                end
                            end
                        end
                    else
                        warn_line(line_no, "Unknown key '" .. k .. "' in [CustomPlayerClass]")
                    end
                elseif current_section == "stages" then
                    if k == "stage" then
                        if #raw_stages >= MAX_CUP_STAGES then
                            warn_line(line_no, "Exceeded MAX_CUP_STAGES (" .. tostring(MAX_CUP_STAGES) .. "); extra stage ignored")
                        else
                            local st_rec, st_err = parse_stage_value(raw_v, line_no)
                            if not st_rec then
                                return make_error_cup(line_no, st_err)
                            end
                            raw_stages[#raw_stages + 1] = st_rec
                        end
                    else
                        warn_line(line_no, "Unknown key '" .. k .. "' in [Stages]")
                    end
                else
                    -- Forward-compatible: ignore keys inside unknown sections with a warning
                    warn_line(line_no, "Ignoring key in unknown section [" .. current_section .. "]")
                end
            end
        end
    end

    if not any_non_comment then
        return make_error_cup(1, "File contains no cup data")
    end
    if #raw_stages == 0 then
        return make_error_cup(last_stages_sec_line or line_no, "Cup contains no valid stages")
    end

    -- Resolve effective points list for Cup Selector preview & Cup Default
    local resolved_points
    if point_system_mode == "CUSTOM" or point_system_mode == "CUP_DEFAULT" then
        resolved_points = custom_points_vals or { 10, 6, 4, 3, 2, 1 }
    else
        resolved_points = CupParser.BUILTIN_POINT_TABLES[point_system_mode] or custom_points_vals or { 10, 6, 4, 3, 2, 1 }
    end

    -- Resolve embedded custom CPU class definition (validated against CarCatalogCache on Pre-Start entry)
    local custom_cpu_class_def = nil
    if cpu_class_mode == "CUSTOM" then
        if #custom_cls_entries > 0 then
            custom_cpu_class_def = {
                name        = custom_cls_name or "Cup Custom Class",
                raw_entries = custom_cls_entries,
            }
        else
            warn_line(line_no, "CpuCarClass = CUSTOM but [CustomCpuClass] has no entries")
            cpu_class_mode = "CUP_CLASSES"
        end
    end

    -- Resolve embedded custom Player class definition (validated against CarCatalogCache on Cup selection / Pre-Start)
    local custom_player_class_def = nil
    if player_class_mode == "CUSTOM" then
        if #custom_pcls_entries > 0 then
            custom_player_class_def = {
                name        = custom_pcls_name or "Cup Player Class",
                raw_entries = custom_pcls_entries,
            }
        else
            warn_line(line_no, "PlayerCarClass = CUSTOM but [CustomPlayerClass] has no entries")
            player_class_mode = "ANY_CAR"
        end
    end

    local folder_to_lid   = build_level_folder_map()
    local stages          = {}
    local missing_tracks  = {}
    local missing_seen    = {}
    local has_special_dir = false

    local function add_missing(label)
        local key = string.lower(tostring(label))
        if not missing_seen[key] then
            missing_seen[key] = true
            missing_tracks[#missing_tracks + 1] = tostring(label)
        end
    end

    for _, rs in ipairs(raw_stages) do
        local lid = folder_to_lid[string.lower(rs.folder)]
        if rs.mirrored or rs.reversed then has_special_dir = true end
        if not lid then
            add_missing(rs.folder)
            stages[#stages + 1] = {
                level_id = -1,
                name     = rs.folder,
                folder   = rs.folder,
                laps     = rs.laps,
                mirrored = rs.mirrored,
                reversed = rs.reversed,
                missing  = true,
            }
        else
            local lname = ml.get_level_name(lid) or rs.folder
            local lfold = ml.get_level_folder(lid) or rs.folder
            stages[#stages + 1] = {
                level_id = lid,
                name     = lname,
                folder   = lfold,
                laps     = rs.laps,
                mirrored = rs.mirrored,
                reversed = rs.reversed,
                missing  = false,
            }
        end
    end

    local valid = (#stages > 0) and (#missing_tracks == 0)
    local resolved_qualify = (qualify_pos ~= nil) and clamp(qualify_pos, 1, num_cars) or nil
    local resolved_unlock  = (unlock_pos ~= nil) and clamp(unlock_pos, 1, num_cars) or nil

    return {
        cup_id               = -1,
        cup_key              = cup_key,
        source               = source,
        catalog              = catalog,
        source_path          = full_rel_path,
        is_modcup            = true,
        name                 = name,
        base_name            = name,
        folder               = folder,
        game_mode            = game_mode or GameModes.DEFAULT,
        cup_difficulty       = cup_difficulty,
        obtain               = obtain,
        num_tries            = num_tries,
        qualify_pos          = resolved_qualify,
        unlock_pos           = resolved_unlock,
        stages               = stages,
        original_stages      = CupParser.clone_stages(stages),
        num_cars             = num_cars,
        points               = resolved_points,
        point_system_mode    = point_system_mode,
        custom_points_name   = custom_points_name,
        classes                 = classes,
        player_class_mode       = player_class_mode,
        custom_player_class_def = custom_player_class_def,
        cpu_class_mode          = cpu_class_mode,
        custom_cpu_class_def    = custom_cpu_class_def,
        cpu_car_pool         = cpu_car_pool,
        cpu_custom_skins     = cpu_custom_skins,
        pickups              = pickups,
        has_special_dir      = has_special_dir,
        missing_tracks       = missing_tracks,
        valid                = valid,
        parse_error          = nil,
    }
end

function CupParser.list_base_cups()
    local cups = {}
    local files = ml.list_files and ml.list_files(CupParser.MOD_CUPS_REL) or nil
    if not files then return cups end
    for _, fname in ipairs(files) do
        local stem = (not CupParser.is_deleted_index_file(fname)) and fname:match("^(.+)%.[Tt][Xx][Tt]$") or nil
        if stem and stem ~= "" then
            local full = CupParser.MOD_CUPS_REL .. "/" .. fname
            local parsed = CupParser.parse_from_txt(full, stem, { require_stages = true })
            if parsed then
                cups[#cups + 1] = parsed
            end
        end
    end
    table.sort(cups, function(a, b)
        local la = string.lower(a.name or "")
        local lb = string.lower(b.name or "")
        if la ~= lb then return la < lb end
        return string.lower(a.folder or "") < string.lower(b.folder or "")
    end)
    return cups
end

function CupParser.list_mod_custom_cups()
    local cups = {}
    local files = ml.list_files and ml.list_files(CupParser.MOD_CUPS_REL) or nil
    if not files then return cups end
    for _, fname in ipairs(files) do
        local stem = fname:match("^(.+)%.[Mm][Oo][Dd][Cc][Uu][Pp]$")
        if stem and stem ~= "" then
            local full = CupParser.MOD_CUPS_REL .. "/" .. fname
            local parsed = CupParser.parse_from_modcup(full, stem)
            if parsed then
                cups[#cups + 1] = parsed
            end
        end
    end
    table.sort(cups, function(a, b)
        local la = string.lower(a.name or "")
        local lb = string.lower(b.name or "")
        if la ~= lb then return la < lb end
        return string.lower(a.folder or "") < string.lower(b.folder or "")
    end)
    return cups
end

-- Checks target directory & cross-catalog/cross-folder collisions for duplicate cup name or filename.
-- save_type: "original" (mod_cups/*.txt) | "mod_custom" (mod_cups/*.modcup)
-- Returns scope ("mod_base"|"mod_custom"|"game"|"cross"|nil), matched_name, matched_file_or_path
function CupParser.find_duplicate(cup_name, file_stem, save_type)
    local target_name = string.lower(trim(cup_name or ""))
    local target_file = string.lower(trim(file_stem or "")):gsub("%.modcup$", ""):gsub("%.txt$", "")
    local all_cups    = CupParser.build_unified_cup_list()

    if save_type == "original" then
        -- 1. Check actual save target: mods/.../mod_cups/*.txt (overwrite target)
        for _, bc in ipairs(CupParser.list_base_cups()) do
            local mfile = string.lower(bc.folder or "")
            local mname = string.lower(trim(bc.name or ""))
            if (target_file ~= "" and mfile == target_file) or (target_name ~= "" and mname == target_name) then
                return "mod_base", bc.name, bc.folder
            end
        end
        -- 2. Check native game cups/ (.txt)
        local total_native = ml.get_total_championships_count and (ml.get_total_championships_count() or 0) or 0
        for cid = 0, total_native - 1 do
            local nname = ml.get_championship_name(cid) or ""
            local nfold = ml.get_championship_folder(cid) or ""
            if (target_file ~= "" and string.lower(nfold) == target_file)
                or (target_name ~= "" and string.lower(trim(nname)) == target_name) then
                return "game", nname, nfold
            end
        end
        local game_files = ml.list_files and ml.list_files("cups") or nil
        if game_files and target_file ~= "" then
            for _, fname in ipairs(game_files) do
                local stem = fname:match("^(.+)%.[Tt][Xx][Tt]$")
                if stem and string.lower(stem) == target_file then
                    return "game", stem, stem
                end
            end
        end
        -- 3. Warn if identical Cup Name exists in any other format/folder (cups/*.modcup, mod_cups/*.modcup)
        if target_name ~= "" then
            for _, c in ipairs(all_cups) do
                if not c.parse_error and string.lower(trim(c.name or "")) == target_name then
                    local sp = c.source_path or (c.folder or "")
                    return "cross", c.name, sp
                end
            end
        end
    else
        -- 1. Check actual save target: mods/.../mod_cups/*.modcup (overwrite target)
        for _, mc in ipairs(CupParser.list_mod_custom_cups()) do
            local mfile = string.lower(mc.folder or "")
            local mname = string.lower(trim(mc.name or ""))
            if (target_file ~= "" and mfile == target_file) or (target_name ~= "" and mname == target_name) then
                return "mod_custom", mc.name, mc.folder
            end
        end
        -- 2. Warn if identical Cup Name exists in any other folder/format (cups/*.txt, cups/*.modcup, mod_cups/*.txt)
        if target_name ~= "" then
            for _, c in ipairs(all_cups) do
                if not c.parse_error and string.lower(trim(c.name or "")) == target_name then
                    local sp = c.source_path or (c.folder or "")
                    return "cross", c.name, sp
                end
            end
        end
    end

    return nil, nil, nil
end

-- Largest-remainder proportional distributor for 6 RVGL rating slots (sum = target_cpus)
function CupParser.scale_class_weights(weights, target_cpus)
    local out = { 0, 0, 0, 0, 0, 0 }
    local sum_w = 0
    for i = 1, 6 do
        sum_w = sum_w + math.max(0, tonumber(weights[i]) or 0)
    end
    if sum_w <= 0 or target_cpus <= 0 then
        return nil
    end
    local assigned = 0
    local remainders = {}
    for i = 1, 6 do
        local w = math.max(0, tonumber(weights[i]) or 0)
        local exact = (w / sum_w) * target_cpus
        local fl = math.floor(exact)
        out[i] = fl
        assigned = assigned + fl
        remainders[i] = { idx = i, rem = exact - fl }
    end
    table.sort(remainders, function(a, b)
        if a.rem ~= b.rem then return a.rem > b.rem end
        return a.idx < b.idx
    end)
    local rem_idx = 1
    while assigned < target_cpus and rem_idx <= 6 do
        local slot = remainders[rem_idx].idx
        out[slot] = out[slot] + 1
        assigned = assigned + 1
        rem_idx = rem_idx + 1
    end
    return out
end

-- Computes the 6-rating RVGL Classes array summing strictly to (total_cars - 1)
function CupParser.build_export_classes(total_cars, class_mode, cup_classes, human_players, allow_custom)
    local target_cpus = math.max(0, (tonumber(total_cars) or 8) - 1)
    if not CupParser.EXPORTABLE_CLASS_MODES[class_mode] then
        return nil
    end

    -- Forced Rookie..Super Pro (0..5)
    local forced_r = FORCED_CLASS_RATING[class_mode]
    if forced_r ~= nil then
        local out = { 0, 0, 0, 0, 0, 0 }
        out[forced_r + 1] = target_cpus
        return out
    end

    -- Any Rating (Wildcard): 0..4 on Stock Only, 0..5 on Stock + Custom
    if class_mode == "WILDCARD" then
        local max_slot = allow_custom and 6 or 5
        local out = { 0, 0, 0, 0, 0, 0 }
        for _ = 1, target_cpus do
            local slot = math.random(1, max_slot)
            out[slot] = out[slot] + 1
        end
        return out
    end

    -- Cup Classes: scale current cup's CLASSES array proportionally to (total_cars - 1)
    if class_mode == "CUP_CLASSES" and cup_classes then
        local scaled = CupParser.scale_class_weights(cup_classes, target_cpus)
        if scaled then return scaled end
    end

    -- Match Players (or fallback when Cup Classes has no CLASSES array): equal share across players' standard ratings (0..5)
    local p_weights = { 0, 0, 0, 0, 0, 0 }
    local any_valid = false
    for _, hp in ipairs(human_players or {}) do
        local r = ml.get_car_model_rating and ml.get_car_model_rating(hp.model_id) or nil
        if r and r >= 0 and r <= 5 then
            p_weights[r + 1] = p_weights[r + 1] + 1
            any_valid = true
        end
    end
    if not any_valid then
        return nil
    end
    return CupParser.scale_class_weights(p_weights, target_cpus)
end

-- Builds a Points array of exact length `total_cars` (truncating overflow, padding 0s if shorter)
function CupParser.build_export_points(scheme_points, total_cars)
    local src = scheme_points or { 10, 6, 4, 3, 2, 1 }
    local out = {}
    for i = 1, total_cars do
        out[i] = tonumber(src[i]) or 0
    end
    return out
end

-- Builds the unified Championship cup catalog (loads both .txt and .modcup from cups/ and mods/.../mod_cups/):
--   1. Vanilla stock cups (Bronze -> Silver -> Gold -> Platinum)            [catalog="stock"]
--   2. Original .txt cups from <RVGL>/cups/ (A-Z)                           [catalog="game"]
--   3. Original .txt cups from mods/.../mod_cups/ (A-Z)                     [catalog="mod_base"]
--   4. Mod Custom .modcup cups from cups/ & mods/.../mod_cups/ (A-Z)        [catalog="mod_custom"]
function CupParser.build_unified_cup_list()
    local stock_cups      = {}
    local game_cups       = {}
    local mod_base_cups   = {}
    local mod_custom_cups = {}
    local seen_cups_txt   = {}

    local function cup_sort_alpha(a, b)
        local la = string.lower(a.name or "")
        local lb = string.lower(b.name or "")
        if la ~= lb then return la < lb end
        local fa = string.lower(a.folder or "")
        local fb = string.lower(b.folder or "")
        if fa ~= fb then return fa < fb end
        return string.lower(a.source_path or "") < string.lower(b.source_path or "")
    end

    -- 1. Native RVGL cups (Vanilla stock + game cups/*.txt loaded by RVGL)
    local total_native = ml.get_total_championships_count and (ml.get_total_championships_count() or 0) or 0
    for cid = 0, total_native - 1 do
        local parsed = CupParser.parse(cid)
        if parsed then
            if parsed.folder and parsed.folder ~= "" then
                seen_cups_txt[string.lower(parsed.folder) .. ".txt"] = true
            end
            if parsed.source_path and parsed.source_path ~= "" then
                local bn = parsed.source_path:match("([^/\\]+)$")
                if bn then seen_cups_txt[string.lower(bn)] = true end
            end
            if parsed.catalog == "stock" then
                stock_cups[#stock_cups + 1] = parsed
            else
                game_cups[#game_cups + 1] = parsed
            end
        end
    end

    -- 2. Direct scan of <RVGL>/cups/: pick up .modcup files + any .txt not yet in RVGL's native list
    local game_files = ml.list_files and ml.list_files("cups") or nil
    if game_files then
        for _, fname in ipairs(game_files) do
            local low = string.lower(fname)
            local mod_stem = fname:match("^(.+)%.[Mm][Oo][Dd][Cc][Uu][Pp]$")
            if mod_stem and mod_stem ~= "" then
                local full = "cups/" .. fname
                local parsed = CupParser.parse_from_modcup(full, mod_stem, {
                    source  = "mod_custom",
                    catalog = "mod_custom",
                    cup_key = "file:" .. string.lower(full),
                })
                if parsed then
                    mod_custom_cups[#mod_custom_cups + 1] = parsed
                end
            else
                local txt_stem = fname:match("^(.+)%.[Tt][Xx][Tt]$")
                if txt_stem and txt_stem ~= "" and not seen_cups_txt[low] then
                    local full = "cups/" .. fname
                    local parsed = CupParser.parse_from_txt(full, txt_stem, {
                        source         = "game_txt",
                        catalog        = "game",
                        cup_key        = "file:" .. string.lower(full),
                        require_stages = true,
                    })
                    if parsed then
                        game_cups[#game_cups + 1] = parsed
                    end
                end
            end
        end
    end

    -- 3. Direct scan of mods/.../mod_cups/: load both .txt (Original format) and .modcup (Mod Custom format)
    local mod_files = ml.list_files and ml.list_files(CupParser.MOD_CUPS_REL) or nil
    if mod_files then
        for _, fname in ipairs(mod_files) do
            if not CupParser.is_deleted_index_file(fname) then
                local mod_stem = fname:match("^(.+)%.[Mm][Oo][Dd][Cc][Uu][Pp]$")
                if mod_stem and mod_stem ~= "" then
                    local full = CupParser.MOD_CUPS_REL .. "/" .. fname
                    local parsed = CupParser.parse_from_modcup(full, mod_stem)
                    if parsed then
                        mod_custom_cups[#mod_custom_cups + 1] = parsed
                    end
                else
                    local txt_stem = fname:match("^(.+)%.[Tt][Xx][Tt]$")
                    if txt_stem and txt_stem ~= "" then
                        local full = CupParser.MOD_CUPS_REL .. "/" .. fname
                        local parsed = CupParser.parse_from_txt(full, txt_stem, {
                            require_stages = true,
                        })
                        if parsed then
                            mod_base_cups[#mod_base_cups + 1] = parsed
                        end
                    end
                end
            end
        end
    end

    if ml.file_exists and ml.file_exists(CupParser.MOD_CUPS_REL .. "/" .. CupParser.DELETED_INDEX_FILENAME) then
        CupParser.refresh_deleted_index()
    end

    table.sort(stock_cups, function(a, b)
        local oa = a.vanilla_order or 99
        local ob = b.vanilla_order or 99
        if oa ~= ob then return oa < ob end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)
    table.sort(game_cups, cup_sort_alpha)
    table.sort(mod_base_cups, cup_sort_alpha)
    table.sort(mod_custom_cups, cup_sort_alpha)

    local merged = {}
    for _, c in ipairs(stock_cups)      do merged[#merged + 1] = c end
    for _, c in ipairs(game_cups)       do merged[#merged + 1] = c end
    for _, c in ipairs(mod_base_cups)   do merged[#merged + 1] = c end
    for _, c in ipairs(mod_custom_cups) do merged[#merged + 1] = c end

    local count_original = #stock_cups + #game_cups + #mod_base_cups
    return merged, count_original, #mod_custom_cups
end

-- Filters unified cup list by source ("all" | "original" | "mod_custom") and space-separated words anywhere in Cup Name
function CupParser.filter_unified_cups(all_cups, source_filter, search_text)
    local out = {}
    local words = {}
    for w in string.lower(trim(search_text or "")):gmatch("%S+") do
        words[#words + 1] = w
    end

    for _, cup in ipairs(all_cups or {}) do
        local src_ok = true
        if source_filter == "original" then
            src_ok = (cup.catalog == "stock" or cup.catalog == "game" or cup.catalog == "mod_base")
        elseif source_filter == "mod_custom" then
            src_ok = (cup.catalog == "mod_custom")
        end

        if src_ok then
            local name_ok = true
            if #words > 0 then
                local lname = string.lower(cup.name or "")
                for _, w in ipairs(words) do
                    if not lname:find(w, 1, true) then
                        name_ok = false
                        break
                    end
                end
            end
            if name_ok then
                out[#out + 1] = cup
            end
        end
    end
    return out
end

-- Shared visible-row calculation for unified Cup Selector track preview (4-line metadata layout)
function CupParser.get_mod_cup_visible_rows(sh)
    local screen_h = sh or 1080
    local top_y    = 58
    local total_h  = screen_h - 130
    local frame_h  = total_h - 82
    local list_top = top_y + 320
    local list_bot = (top_y + frame_h) - 20
    local avail    = math.max(116, list_bot - list_top)
    return math.max(1, math.floor(avail / 56))
end

-- Serializes and writes a 100% standard RVGL cup .txt file into mods/splitscreen_championship_data/mod_cups/
function CupParser.export_original_cup(form, app)
    local cup = app and app.cup_data or nil
    if not cup or not cup.stages or #cup.stages == 0 or #cup.stages > CupParser.MAX_ORIGINAL_STAGES
        or CupParser.count_missing_stages(cup) > 0
        or not GameModes.supports_original_txt(app.opt_game_mode)
        or CustomCpuClasses.get_player_mode_id(app.opt_player_class_idx) ~= "ANY_CAR" then
        return false, nil, nil
    end

    local clean_name = trim((form.cup_name or ""):gsub('"', ""):gsub("[\r\n]", " "))
    local clean_file = trim((form.file_name or ""):gsub("%.modcup$", ""):gsub("%.txt$", ""):gsub("[^A-Za-z0-9_%-]", ""))
    if clean_name == "" or clean_file == "" then
        return false, nil, nil
    end

    local pcount     = math.max(1, tonumber(app.player_count) or 1)
    local raw_total  = pcount + (app.opt_cpu_count or 0)
    if raw_total < 4 or raw_total > MAX_NATIVE_CARS then
        return false, nil, nil
    end
    local total_cars = raw_total
    local class_mode = CustomCpuClasses.get_mode_id(app.opt_cpu_class_idx)
    local classes    = CupParser.build_export_classes(
        total_cars, class_mode, cup.classes, app.human_players, app.opt_allow_custom == true
    )
    if not classes then
        return false, nil, nil
    end

    local scheme = app.point_schemes[app.opt_scheme_idx] or app.point_schemes[1]
    local points = CupParser.build_export_points(scheme and scheme.points or nil, total_cars)

    local diff_val        = clamp(tonumber(form.difficulty) or 0, 0, 4)
    local obtain_val      = clamp(tonumber(form.obtain) or 0, -1, 4)
    local raw_tries       = tonumber(form.num_tries)
    local tries_val       = (raw_tries and raw_tries >= 0) and clamp(math.floor(raw_tries), 0, 100) or 3
    local max_orig_pos    = math.min(3, total_cars)
    local qualify_val     = clamp(tonumber(form.qualify_pos) or max_orig_pos, 1, max_orig_pos)
    local unlock_val      = clamp(tonumber(form.unlock_pos) or max_orig_pos, 1, max_orig_pos)

    local cls_parts = {}
    for i = 1, 6 do cls_parts[i] = tostring(classes[i]) end
    local pts_parts = {}
    for i = 1, #points do pts_parts[i] = tostring(points[i]) end

    local lines = {
        string.format('Name        "%s"', clean_name),
        string.format("Difficulty  %d", diff_val),
        string.format("Obtain      %d", obtain_val),
        "",
        string.format("NumCars     %d  ; Number of cars [4 - 16]", total_cars),
        string.format("NumTries    %d   ; Number of retry attempts", tries_val),
        string.format("QualifyPos  %d   ; The minimum finish position to qualify per race", qualify_val),
        string.format("UnlockPos   %d   ; The minimum overall podium position to unlock the next cup", unlock_val),
        "",
        string.format("Classes     %s       ; Number of CPU cars picked from each rating", table.concat(cls_parts, ",")),
        string.format("Points      %s  ; Points obtained for each position", table.concat(pts_parts, ",")),
        "",
        "",
        "; Stages [0 - 15]: level laps mirrored reversed",
        "",
    }

    local forced_laps = (app.opt_laps_override and app.opt_laps_override > 0) and app.opt_laps_override or nil
    for i, st in ipairs(cup.stages) do
        local eff_laps = forced_laps or clamp(tonumber(st.laps) or 3, 1, math.max(99, MAX_LAPS_OVERRIDE))
        local folder_tok = st.folder
        if (not folder_tok or folder_tok == "") and st.level_id ~= nil and ml.get_level_folder then
            folder_tok = ml.get_level_folder(st.level_id) or "nhood1"
        end
        local folder_fmt = folder_tok:find("%s") and ('"' .. folder_tok .. '"') or folder_tok
        local mir_tok = (st.mirrored == true) and "true" or "false"
        local rev_tok = (st.reversed == true) and "true" or "false"
        lines[#lines + 1] = string.format("STAGE %-4d  %s %d %s %s", i - 1, folder_fmt, eff_laps, mir_tok, rev_tok)
    end

    ml.create_dir(DATA_DIR)
    ml.create_dir(CupParser.MOD_CUPS_SUBDIR)
    local rel_under_mods = CupParser.MOD_CUPS_SUBDIR .. "/" .. clean_file .. ".txt"
    local ok = ml.write_file(rel_under_mods, table.concat(lines, "\n") .. "\n", false)
    if not ok then
        return false, nil, nil
    end
    CupParser.refresh_deleted_index()

    local meta = {
        save_type   = "original",
        game_mode   = GameModes.DEFAULT,
        name        = clean_name,
        file_stem   = clean_file,
        full_path   = "mods/" .. rel_under_mods,
        num_cars    = total_cars,
        points      = points,
        classes     = classes,
        difficulty  = diff_val,
        obtain      = obtain_val,
        num_tries   = tries_val,
        qualify_pos = qualify_val,
        unlock_pos  = unlock_val,
        forced_laps = forced_laps,
    }
    log_info(string.format("Exported original cup '%s' -> %s (%d stages, %d cars)",
        clean_name, meta.full_path, #cup.stages, total_cars))
    return true, meta.full_path, meta
end

-- Serializes and writes a full-featured custom .modcup file into mods/splitscreen_championship_data/mod_cups/
function CupParser.export_mod_custom_cup(form, app)
    local cup = app and app.cup_data or nil
    if not cup or not cup.stages or #cup.stages == 0 or CupParser.count_missing_stages(cup) > 0 then
        return false, nil, nil
    end

    local clean_name = trim((form.cup_name or ""):gsub("[\r\n]", " "))
    local clean_file = trim((form.file_name or ""):gsub("%.modcup$", ""):gsub("%.txt$", ""):gsub("[^A-Za-z0-9_%-]", ""))
    if clean_name == "" or clean_file == "" then
        return false, nil, nil
    end

    local pcount        = math.max(1, tonumber(app.player_count) or 1)
    local total_cars    = clamp(pcount + (app.opt_cpu_count or 0), 2, MAX_TOTAL_CARS)
    local game_mode_val = GameModes.resolve(app.opt_game_mode, true) or GameModes.DEFAULT
    local diff_val      = clamp(tonumber(form.difficulty) or 0, 0, 4)
    local obtain_val  = clamp(tonumber(form.obtain) or 0, -1, 4)
    local raw_tries   = tonumber(form.num_tries)
    local tries_val   = raw_tries and clamp(math.floor(raw_tries), -1, 100) or -1
    local qualify_val = clamp(tonumber(form.qualify_pos) or total_cars, 1, total_cars)
    local unlock_val  = clamp(tonumber(form.unlock_pos) or total_cars, 1, total_cars)
    local pickups_b   = (app.opt_pickups == true)
    local allow_cust  = (app.opt_allow_custom == true)
    local cust_skins  = (app.opt_cpu_custom_skins == true)

    -- Point system: built-in IDs save by ID; Cup Default or point_schemes.txt custom schemes embed full [CustomPoints]
    local scheme = app.point_schemes[app.opt_scheme_idx] or app.point_schemes[1]
    local scheme_id = (scheme and scheme.id) or "CUP_DEFAULT"
    local pt_mode
    local custom_pts_name = nil
    local custom_pts_vals = nil
    if CupParser.BUILTIN_POINT_TABLES[scheme_id] then
        pt_mode = scheme_id
    else
        pt_mode = "CUSTOM"
        custom_pts_vals = {}
        for _, v in ipairs((scheme and scheme.points) or { 10, 6, 4, 3, 2, 1 }) do
            custom_pts_vals[#custom_pts_vals + 1] = tonumber(v) or 0
        end
        if scheme_id == "CUP_DEFAULT" then
            custom_pts_name = cup.custom_points_name
        else
            custom_pts_name = scheme and scheme.name or nil
        end
    end

    -- Player Car Class: built-in mode IDs save by ID; custom classes (file or cup-embedded) embed full [CustomPlayerClass]
    local custom_pcls = CustomCpuClasses.get_player_by_idx(app.opt_player_class_idx)
    local pcls_mode_out
    local custom_pcls_def_out = nil
    if custom_pcls then
        pcls_mode_out = "CUSTOM"
        local pentries_copy = {}
        for _, e in ipairs(custom_pcls.raw_entries or {}) do
            pentries_copy[#pentries_copy + 1] = e
        end
        custom_pcls_def_out = {
            name        = custom_pcls.name or "Cup Player Class",
            raw_entries = pentries_copy,
        }
    else
        pcls_mode_out = CustomCpuClasses.get_player_mode_id(app.opt_player_class_idx)
    end

    -- CPU Car Class: built-in mode IDs save by ID; custom classes (file or cup-embedded) embed full [CustomCpuClass]
    local custom_cls = CustomCpuClasses.get_by_idx(app.opt_cpu_class_idx)
    local cls_mode_out
    local custom_cls_def_out = nil
    local classes_weights_out = nil
    if custom_cls then
        cls_mode_out = "CUSTOM"
        local entries_copy = {}
        for _, e in ipairs(custom_cls.raw_entries or {}) do
            entries_copy[#entries_copy + 1] = e
        end
        custom_cls_def_out = {
            name        = custom_cls.name or "Cup Custom Class",
            raw_entries = entries_copy,
        }
        if custom_cls.all_custom then
            allow_cust = true
        end
    else
        cls_mode_out = CustomCpuClasses.get_mode_id(app.opt_cpu_class_idx)
    end
    if (cls_mode_out == "CUP_CLASSES" or pcls_mode_out == "CUP_CLASSES") and cup.classes and #cup.classes >= 6 then
        classes_weights_out = {
            math.max(0, tonumber(cup.classes[1]) or 0),
            math.max(0, tonumber(cup.classes[2]) or 0),
            math.max(0, tonumber(cup.classes[3]) or 0),
            math.max(0, tonumber(cup.classes[4]) or 0),
            math.max(0, tonumber(cup.classes[5]) or 0),
            math.max(0, tonumber(cup.classes[6]) or 0),
        }
    end

    local pool_tok = allow_cust and "custom" or "stock"

    local lines = {
        "# RVGL Split-Screen Championship - Custom Cup Definition (.modcup)",
        "# Editable in any text editor. Lines starting with #, ;, or -- are comments.",
        "",
        "[Cup]",
        string.format("FormatVersion = %d", CupParser.MODCUP_FORMAT_VER),
        "GameMode = " .. game_mode_val,
        "Name = " .. CupParser.modcup_quote_if_needed(clean_name),
        string.format("Difficulty = %d", diff_val),
        string.format("Obtain = %d", obtain_val),
        "",
        "[Rules]",
        string.format("NumCars = %d", total_cars),
        string.format("NumTries = %d", tries_val),
        string.format("QualifyPos = %d", qualify_val),
        string.format("UnlockPos = %d", unlock_val),
        "Pickups = " .. (pickups_b and "true" or "false"),
        "PointSystem = " .. pt_mode,
        "PlayerCarClass = " .. pcls_mode_out,
        "CpuCarClass = " .. cls_mode_out,
    }
    if classes_weights_out then
        local cp = {}
        for i = 1, 6 do cp[i] = tostring(classes_weights_out[i]) end
        lines[#lines + 1] = "Classes = " .. table.concat(cp, ", ")
    end
    lines[#lines + 1] = "CpuCarPool = " .. pool_tok
    lines[#lines + 1] = "CpuCustomSkins = " .. (cust_skins and "true" or "false")

    if pt_mode == "CUSTOM" and custom_pts_vals and #custom_pts_vals > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "[CustomPoints]"
        if custom_pts_name and trim(custom_pts_name) ~= "" then
            lines[#lines + 1] = "Name = " .. CupParser.modcup_quote_if_needed(trim(custom_pts_name))
        end
        local pp = {}
        for i = 1, #custom_pts_vals do pp[i] = tostring(custom_pts_vals[i]) end
        lines[#lines + 1] = "Points = " .. table.concat(pp, ", ")
    end

    if pcls_mode_out == "CUSTOM" and custom_pcls_def_out then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "[CustomPlayerClass]"
        lines[#lines + 1] = "Name = " .. CupParser.modcup_quote_if_needed(custom_pcls_def_out.name)
        local pep = {}
        for _, entry in ipairs(custom_pcls_def_out.raw_entries) do
            pep[#pep + 1] = CupParser.modcup_quote_if_needed(entry)
        end
        lines[#lines + 1] = "Entries = " .. table.concat(pep, ", ")
    end

    if cls_mode_out == "CUSTOM" and custom_cls_def_out then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "[CustomCpuClass]"
        lines[#lines + 1] = "Name = " .. CupParser.modcup_quote_if_needed(custom_cls_def_out.name)
        local ep = {}
        for _, entry in ipairs(custom_cls_def_out.raw_entries) do
            ep[#ep + 1] = CupParser.modcup_quote_if_needed(entry)
        end
        lines[#lines + 1] = "Entries = " .. table.concat(ep, ", ")
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "[Stages]"
    lines[#lines + 1] = "# Format: Stage = <track_folder>, <laps>, <mirrored>, <reversed>"

    local forced_laps = (app.opt_laps_override and app.opt_laps_override > 0) and app.opt_laps_override or nil
    for _, st in ipairs(cup.stages) do
        local eff_laps = forced_laps or clamp(tonumber(st.laps) or 3, 1, math.max(99, MAX_LAPS_OVERRIDE))
        local folder_tok = st.folder
        if (not folder_tok or folder_tok == "") and st.level_id ~= nil and ml.get_level_folder then
            folder_tok = ml.get_level_folder(st.level_id) or "nhood1"
        end
        local mir_tok = (st.mirrored == true) and "true" or "false"
        local rev_tok = (st.reversed == true) and "true" or "false"
        lines[#lines + 1] = string.format("Stage = %s, %d, %s, %s",
            CupParser.modcup_quote_if_needed(folder_tok), eff_laps, mir_tok, rev_tok)
    end

    ml.create_dir(DATA_DIR)
    ml.create_dir(CupParser.MOD_CUPS_SUBDIR)
    local rel_under_mods = CupParser.MOD_CUPS_SUBDIR .. "/" .. clean_file .. ".modcup"
    local ok = ml.write_file(rel_under_mods, table.concat(lines, "\n") .. "\n", false)
    if not ok then
        return false, nil, nil
    end
    CupParser.refresh_deleted_index()

    local resolved_pts = custom_pts_vals or CupParser.BUILTIN_POINT_TABLES[pt_mode] or { 10, 6, 4, 3, 2, 1 }
    local meta = {
        save_type            = "mod_custom",
        game_mode            = game_mode_val,
        name                 = clean_name,
        file_stem            = clean_file,
        full_path            = "mods/" .. rel_under_mods,
        num_cars             = total_cars,
        points               = resolved_pts,
        point_system_mode    = pt_mode,
        custom_points_name   = custom_pts_name,
        classes                 = classes_weights_out,
        player_class_mode       = pcls_mode_out,
        custom_player_class_def = custom_pcls_def_out,
        cpu_class_mode          = cls_mode_out,
        custom_cpu_class_def    = custom_cls_def_out,
        cpu_car_pool         = pool_tok,
        cpu_custom_skins     = cust_skins,
        pickups              = pickups_b,
        difficulty           = diff_val,
        obtain               = obtain_val,
        num_tries            = tries_val,
        qualify_pos          = qualify_val,
        unlock_pos           = unlock_val,
        forced_laps          = forced_laps,
    }
    log_info(string.format("Exported mod custom cup '%s' -> %s (%d stages, %d cars)",
        clean_name, meta.full_path, #cup.stages, total_cars))
    return true, meta.full_path, meta
end

-- ################################################################################################################################ --
-- MODULE 3: POINT SCHEMES
-- ################################################################################################################################ --

local PointSchemes = {}

function PointSchemes.build_list(cup_points, cup_points_name)
    local cup_label = (cup_points_name and trim(cup_points_name) ~= "")
        and Locale.t("scheme_cup_named", trim(cup_points_name))
        or Locale.t("scheme_cup")
    local schemes = {
        { id = "CUP_DEFAULT",  name = cup_label,                        points = cup_points or { 10, 6, 4, 3, 2, 1 } },
        { id = "CLASSIC",      name = Locale.t("scheme_classic"),       points = CupParser.BUILTIN_POINT_TABLES.CLASSIC },
        { id = "EXTENDED_12",  name = Locale.t("scheme_extended"),      points = CupParser.BUILTIN_POINT_TABLES.EXTENDED_12 },
        { id = "EXTENDED_20",  name = Locale.t("scheme_extended_20"),   points = CupParser.BUILTIN_POINT_TABLES.EXTENDED_20 },
        { id = "FULL_GRID_30", name = Locale.t("scheme_full_30"),       points = CupParser.BUILTIN_POINT_TABLES.FULL_GRID_30 },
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
    saved_settings             = nil,
    cup_unlocks_cache          = nil,
    player_car_unlocks_cache   = nil,
    pause_str_backup           = nil,
    finish_prompt_str_backup   = nil,
    post_race_gui1_btns_backup = nil,
    pause_override             = false,
    standings_override      = false,
    gui1_lock               = false,
    standings_pause         = false,
    standings_pause_pos   = nil,
    standings_pause_color = nil,
    standings_slowed_cpus = nil,
    gui1_normal_pos       = nil,
    gui0_normal_pos       = nil,
    cup_cam_override        = false,
    gui20_override          = false,
    gui2_override           = false,
    gui2_str_backup         = nil,
    podium_backup           = nil,
    track_sfx_muted         = false,
    nav_sfx_muted           = false,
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

function SettingsBackup.apply_temp_player_car_locks(allowed_set)
    if not allowed_set or not ml.set_car_model_unlocked or not ml.is_car_model_unlocked then return false end
    local total = (ml.get_total_car_models_count and ml.get_total_car_models_count()) or 0
    if total <= 0 then return false end
    if not SettingsBackup.player_car_unlocks_cache then
        local snap = {}
        for mid = 0, total - 1 do
            snap[mid] = (ml.is_car_model_unlocked(mid) == true)
        end
        SettingsBackup.player_car_unlocks_cache = snap
    end
    for mid = 0, total - 1 do
        ml.set_car_model_unlocked(mid, allowed_set[mid] == true)
    end
    return true
end

function SettingsBackup.restore_temp_player_car_locks()
    local cache = SettingsBackup.player_car_unlocks_cache
    if not cache then return end
    if ml.set_car_model_unlocked then
        for mid, was_unlocked in pairs(cache) do
            if was_unlocked ~= nil then
                ml.set_car_model_unlocked(mid, was_unlocked)
            end
        end
    end
    SettingsBackup.player_car_unlocks_cache = nil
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

function SettingsBackup.set_nav_sfx_muted(muted)
    if not ml.enable_gui_sound_type then return end
    if muted and not SettingsBackup.nav_sfx_muted then
        ml.enable_gui_sound_type(0, false)
        SettingsBackup.nav_sfx_muted = true
    elseif not muted and SettingsBackup.nav_sfx_muted then
        ml.enable_gui_sound_type(0, true)
        SettingsBackup.nav_sfx_muted = false
    end
end

function SettingsBackup.set_cup_cam_override(enabled)
    if enabled and not SettingsBackup.cup_cam_override then
        ml.start_gui_override()
        SettingsBackup.cup_cam_override = true
    elseif not enabled and SettingsBackup.cup_cam_override then
        if not SettingsBackup.gui20_override and not SettingsBackup.gui2_override and not SettingsBackup.pause_override and not SettingsBackup.standings_override then
            ml.stop_gui_override()
        end
        SettingsBackup.cup_cam_override = false
    end
end

function SettingsBackup.set_gui20_override(enabled)
    if enabled and not SettingsBackup.gui20_override then
        ml.start_gui_override()
        SettingsBackup.gui20_override = true
    elseif not enabled and SettingsBackup.gui20_override then
        if not SettingsBackup.cup_cam_override and not SettingsBackup.gui2_override and not SettingsBackup.pause_override and not SettingsBackup.standings_override then
            ml.stop_gui_override()
        end
        SettingsBackup.gui20_override = false
    end
end

function SettingsBackup.set_gui2_override(enabled)
    if enabled and not SettingsBackup.gui2_override then
        ml.start_gui_override()
        SettingsBackup.gui2_override = true
    elseif not enabled and SettingsBackup.gui2_override then
        if not SettingsBackup.cup_cam_override and not SettingsBackup.gui20_override and not SettingsBackup.pause_override and not SettingsBackup.standings_override then
            ml.stop_gui_override()
        end
        SettingsBackup.gui2_override = false
    end
end

function SettingsBackup.restore_gui2_patch()
    if SettingsBackup.gui2_str_backup then
        local b = SettingsBackup.gui2_str_backup
        ml.replace_string(b.string_id, b.original_text, b.slots or 2)
        SettingsBackup.gui2_str_backup = nil
    end
end

function SettingsBackup.hide_and_close_gui0()
    local gui = ml.get_gui and ml.get_gui() or -1
    if gui == 0 then
        if ml.get_gui_pos and ml.set_gui_pos then
            local gx, gy = ml.get_gui_pos()
            if gx ~= nil and gy ~= nil and gx >= -50 and gx <= 700 and gy >= -50 and gy <= 520 then
                SettingsBackup.gui0_normal_pos = { x = gx, y = gy }
            end
            -- Move off-screen before closing so GUI 0 never flashes or slides visibly on Podium entry
            ml.set_gui_pos(-600, 1000)
        end
        ml.close_gui()
    elseif gui ~= -1 then
        ml.close_gui()
    end
end

function SettingsBackup.restore_podium_scene()
    local pb = SettingsBackup.podium_backup
    if not pb then return end
    -- Delete remaining podium-spawned VFX objects (Sparks=16, Fireworks=19) backwards to stay immune to index shifts.
    -- Intentionally keep the Cup trophy (48) on the podium so it remains visible after the ceremony.
    if pb.initial_object_count ~= nil and ml.get_object_count and ml.get_object_type then
        local total = ml.get_object_count() or 0
        for oid = total - 1, pb.initial_object_count, -1 do
            local ot = ml.get_object_type(oid)
            if ot == 16 or ot == 19 then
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

-- Target crawl speed (MPH) applied to all CPU cars on Cup Standings entry
SettingsBackup.STANDINGS_CPU_CRAWL_SPEED_MPH = 1.0

-- Slows ALL CPU cars down to a gentle ~2.5 MPH crawl via top_speed only (without touching car
-- controllers or wheel parameters, avoiding both Split-Screen controller=0 crashes and AI stuck resets).
function SettingsBackup.slow_cpu_cars(cpu_cids)
    if SettingsBackup.standings_slowed_cpus ~= nil then return end
    if not ml.is_in_race or not ml.is_in_race() then return end
    if not ml.get_car_top_speed or not ml.set_car_top_speed then return end

    local slowed = {}
    local count = ml.get_car_count and ml.get_car_count() or 0
    local crawl_mph = SettingsBackup.STANDINGS_CPU_CRAWL_SPEED_MPH or 2.5

    for _, cid in ipairs(cpu_cids or {}) do
        if type(cid) == "number" and cid >= 0 and cid < count then
            local orig_speed = ml.get_car_top_speed(cid)
            ml.set_car_top_speed(cid, crawl_mph)
            slowed[#slowed + 1] = { cid = cid, top_speed = orig_speed }
        end
    end

    SettingsBackup.standings_slowed_cpus = slowed
    if #slowed > 0 then
        log_info(string.format("Slowed %d CPU car(s) to %.1f MPH crawl for Cup Standings.", #slowed, crawl_mph))
    end
end

function SettingsBackup.restore_cpu_cars()
    local slowed = SettingsBackup.standings_slowed_cpus
    SettingsBackup.standings_slowed_cpus = nil
    if not slowed or not ml.is_in_race or not ml.is_in_race() then return end
    if not ml.set_car_top_speed then return end

    local count = ml.get_car_count and ml.get_car_count() or 0
    for _, rec in ipairs(slowed) do
        if rec.cid >= 0 and rec.cid < count and rec.top_speed ~= nil then
            ml.set_car_top_speed(rec.cid, rec.top_speed)
        end
    end
end

-- Holds an input-locked, off-screen native Pause Menu (GUI 1) during POST_RACE_* and in-race
-- STAGE_TRANSITION_FADE so Up/Down spectator car-switching and Esc are locked cleanly.
-- When armed_quit is true (final stage returning to a custom frontend), disables gui_override
-- and pins cursor to quit_row (Quit, string_id 138) so RVGL's native Quit tears down cleanly.
function SettingsBackup.maintain_gui1_lock(armed_quit, quit_row)
    if not SettingsBackup.gui1_lock then return end
    if not ml.is_in_race() then
        SettingsBackup.set_standings_pause(false)
        return
    end

    SettingsBackup.set_standings_override(not (armed_quit == true))
    SettingsBackup.set_nav_sfx_muted(true)

    local gui = ml.get_gui and ml.get_gui() or -1
    if gui ~= 1 then
        if SettingsBackup.standings_pause_color == nil and ml.get_gui_color then
            SettingsBackup.standings_pause_color = ml.get_gui_color()
        end
        ml.open_gui(1)
        if SettingsBackup.standings_pause_color ~= nil and ml.set_gui_color then
            ml.set_gui_color(SettingsBackup.standings_pause_color)
        end
        gui = ml.get_gui and ml.get_gui() or -1
    end

    if gui == 1 then
        if SettingsBackup.standings_pause_color ~= nil and ml.set_gui_color then
            if ml.get_gui_color and ml.get_gui_color() ~= SettingsBackup.standings_pause_color then
                ml.set_gui_color(SettingsBackup.standings_pause_color)
            end
        end
        if ml.get_gui_pos and ml.set_gui_pos then
            local gx, gy = ml.get_gui_pos()
            if gx ~= nil and gy ~= nil and gx >= -50 and gx <= 700 and gy >= -50 and gy <= 520 then
                if SettingsBackup.standings_pause_pos == nil then
                    SettingsBackup.standings_pause_pos = { x = gx, y = gy }
                end
                SettingsBackup.gui1_normal_pos = { x = gx, y = gy }
            end
            local park_y = (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.podium_quit_gui1_park_y) or 1550
            if park_y < 680 then park_y = 680 end
            if gx == nil or gy == nil or gx > -400 or gy < (park_y - 50) then
                -- Park off the LEFT edge (x = -600) so RVGL's left-entry slide-in never crosses the
                -- visible screen (avoiding any diagonal flash), while park_y (~1550) times GUI 21
                -- to open cleanly right after POST_RACE_STANDINGS finishes sliding out.
                ml.set_gui_pos(-600, park_y)
            end
        end
        -- Pin hidden Pause Menu cursor: to quit_row (Quit 138) when armed for native custom-frontend exit,
        -- otherwise to row 0 (Continue) so Left/Right in -dev mode never cycles Edit Mode.
        if ml.set_current_gui_selected_response then
            local target_row = (armed_quit and quit_row ~= nil) and quit_row or 0
            local sel = ml.get_current_gui_selected_response and ml.get_current_gui_selected_response()
            if sel ~= target_row then
                ml.set_current_gui_selected_response(target_row)
            end
        end
    end
end

function SettingsBackup.set_gui1_lock(enabled)
    if enabled then
        if not SettingsBackup.gui1_lock then
            SettingsBackup.gui1_lock = true
            if ml.get_gui_color then
                SettingsBackup.standings_pause_color = ml.get_gui_color()
            end
        end
        SettingsBackup.maintain_gui1_lock()
    else
        local was_active = SettingsBackup.gui1_lock
        local saved_pos  = SettingsBackup.standings_pause_pos
        local saved_col  = SettingsBackup.standings_pause_color
        SettingsBackup.gui1_lock             = false
        SettingsBackup.standings_pause_pos   = nil
        SettingsBackup.standings_pause_color = nil

        if was_active or saved_pos ~= nil then
            local gui = ml.get_gui and ml.get_gui() or -1
            if gui == 1 then
                local restore_pos = saved_pos or SettingsBackup.gui1_normal_pos
                if restore_pos and ml.set_gui_pos then
                    ml.set_gui_pos(restore_pos.x, restore_pos.y)
                end
                if ml.close_gui then
                    ml.close_gui()
                end
            end
            if saved_col ~= nil and ml.set_gui_color then
                ml.set_gui_color(saved_col)
            end
            SettingsBackup.set_nav_sfx_muted(false)
        end
    end
end

-- Keeps spectator car-switching/Esc locked via hidden GUI 1 during Post-Race Standings
-- and the in-race Stage Transition Fade.
function SettingsBackup.maintain_standings_pause(armed_quit, quit_row)
    if not SettingsBackup.standings_pause then return end
    if not ml.is_in_race() then
        SettingsBackup.set_standings_pause(false)
        return
    end

    SettingsBackup.maintain_gui1_lock(armed_quit, quit_row)
end

function SettingsBackup.set_standings_pause(enabled, cpu_cids)
    if enabled then
        if not SettingsBackup.standings_pause then
            SettingsBackup.standings_pause = true
            SettingsBackup.set_gui1_lock(true)
            SettingsBackup.slow_cpu_cars(cpu_cids)
        end
        SettingsBackup.maintain_standings_pause()
    else
        SettingsBackup.standings_pause = false
        SettingsBackup.restore_cpu_cars()
        SettingsBackup.set_gui1_lock(false)
    end
end

-- RVGL string_id 526 = "Press Pause to continue" (universal across all RVGL language files)
SettingsBackup.FINISH_PROMPT_STR_ID = 526

function SettingsBackup.set_finish_prompt_hidden(hidden)
    if hidden then
        if SettingsBackup.finish_prompt_str_backup ~= nil then return end
        if not ml.read_string or not ml.replace_string then return end
        local sid = SettingsBackup.FINISH_PROMPT_STR_ID
        local orig = ml.read_string(sid, 1)
        if orig ~= nil and orig ~= "" then
            SettingsBackup.finish_prompt_str_backup = { string_id = sid, original_text = orig }
            local ok = ml.replace_string(sid, " ", 1)
            local after = ml.read_string(sid, 1)
            log_info(string.format("Hidden native finish prompt string_id=%d ('%s' -> '%s', ok=%s)",
                sid, orig, tostring(after), tostring(ok)))
        end
    else
        local b = SettingsBackup.finish_prompt_str_backup
        if b then
            SettingsBackup.finish_prompt_str_backup = nil
            if ml.replace_string then
                ml.replace_string(b.string_id, b.original_text, 1)
            end
        end
    end
end

function SettingsBackup.restore_post_race_pause_buttons()
    local list = SettingsBackup.post_race_gui1_btns_backup
    if not list then return end
    SettingsBackup.post_race_gui1_btns_backup = nil
    if ml.replace_gui_button then
        for _, b in ipairs(list) do
            ml.replace_gui_button(1, b.idx, b.sid, b.selectable ~= false)
        end
    end
end

function SettingsBackup.restore_all()
    SettingsBackup.restore_post_race_pause_buttons()
    SettingsBackup.set_finish_prompt_hidden(false)
    SettingsBackup.set_standings_pause(false)
    SettingsBackup.restore_pause_patch()
    SettingsBackup.restore_gui2_patch()
    SettingsBackup.set_standings_override(false)
    SettingsBackup.set_gui20_override(false)
    SettingsBackup.set_gui2_override(false)
    SettingsBackup.set_cup_cam_override(false)
    SettingsBackup.set_nav_sfx_muted(false)
    SettingsBackup.restore_temp_player_car_locks()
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

    -- GUI 2 / GUI 20 injection & transition/watchdog guards
    gui20_injected           = false,
    gui20_champ_btn_id       = nil,
    gui20_response_id        = -1,
    gui20_remember           = false,
    gui20_is_splitscreen     = nil, -- true after GUI 19 / Split-Screen return, false after GUI 18/2/0, nil until observed
    gui2_injected            = false,
    gui2_donor               = nil,
    gui2_response_id         = -1,
    gui2_remember            = false,
    gui2_logged              = false,
    gui1_logged              = false,
    menu_stack_dirty         = false, -- true once Lua calls ml.open_gui(), cleared upon reaching GUI 0
    transition_seq           = 0,
    transition_timer_id      = nil,
    transition_started_at    = nil,
    transition_target        = nil,
    transition_fallback_fn   = nil,
    prevmenu_repair_timer_id = nil,
    cup_cam_pulse_active     = false,
    cup_cam_pulse_gui        = nil,
    cup_cam_pulse_target_cid = nil,
    cup_cam_pulse_started_at = 0,
    cup_cam_pulse_hold       = 0,
    cup_cam_saved_color      = nil,
    cup_cam_saved_champ      = nil,
    last_close_gui_time      = 0,
    native_gui_seen_open       = false,
    native_gui_entered_at      = 0,
    native_gui_missing_since   = nil,
    difficulty_confirmed       = false,
    setup_player_idx           = 1,     -- 1..player_count: active player in GUI 4 / GUI 5 / GUI 24
    cars_advancing_next_player = false, -- true after GUI 24 confirm when setup_player_idx < player_count
    gui5_opened_from_lua       = false, -- true when GUI 5 was opened via ml.open_gui(5) (PrevMenu == -1)
    gui4_opened_from_lua       = false, -- true when GUI 4 was opened via ml.open_gui(4) (PrevMenu == -1)
    expecting_native_gui       = nil,   -- 3 | 4 | 5 | nil: target GUI awaited during native camera glide
    expecting_native_since     = nil,
    expecting_recovery_sent    = false,
    car_search_active_until    = nil,
    prestart_initialized       = false, -- preserves Pre-Start edits until returning to SELECT_CUP
    last_non_neg_gui           = -1,
    idle_missing_gui_since     = nil,

    -- Active yes/no modal discriminator: "RESUME_SAVE" | "SKIP_TRACK" | nil
    active_yesno_mode   = nil,

    -- Setup data
    is_single_player     = false,
    player_count         = 2,
    selected_cup_id      = 0,
    cup_source           = "native", -- "native" (cups/) | "game_txt" (cups/*.txt) | "mod_base" (mod_cups/*.txt) | "mod_custom" (.modcup)
    cup_all_list         = {},       -- merged catalog: Vanilla -> Game cups/*.txt -> mod_cups/*.txt -> .modcup (all dirs)
    cup_filtered_list    = {},       -- active subset matching cup_source_filter + cup_search_text
    cup_sel_idx          = 1,        -- 1-based selected index in cup_filtered_list
    cup_source_filter    = "all",    -- "all" | "original" | "mod_custom"
    cup_search_text      = "",       -- live typed search filter
    cup_track_scroll     = 0,        -- 0-based scroll offset for track preview in unified selector
    cup_last_key          = nil,      -- remembers last selected cup key across re-entry
    cup_parse_error_modal   = nil,      -- { line, reason, file } when trying to select a corrupted .modcup
    cup_delete_modal        = nil,      -- { kind = "confirm"|"cannot"|"done", choice, cup, title, msg, file }
    cup_missing_cars_modal  = nil,      -- { kind = "none"|"partial", cup, missing_names, title, msg }
    random_cars_setup_active = false,   -- true while RVGL Random Cars setting is active for GUI 3->4->6 setup
    gui5_entered_at         = nil,      -- timestamp when GUI 5 became active (grace window for additional_unlocks.lua)
    gui5_locks_applied      = false,    -- true while temporary player car locks are enforced in GUI 5
    mod_cups_list        = {},       -- cached parsed mod cups
    mod_cup_idx          = 1,
    mod_cup_track_scroll = 0,
    cup_data             = nil,
    difficulty           = 1,
    human_players        = {}, -- [1..N] = { player_id, name, model_id, skin_id }

    -- Pre-Start Settings cursor & options
    prestart_cursor             = 1,
    prestart_mode               = "RIGHT_MENU", -- "RIGHT_MENU" | "LEFT_TRACKS" | "TRACK_ACTION_MENU" | "EDIT_MAP" | "EDIT_LAPS" | "MOVE_MAP" | "CONFIRM_RESET" | "SAVE_BLOCKED" | "START_BLOCKED" | "SAVE_CUP_FORM" | "SAVE_CONFIRM_OVERWRITE" | "SAVE_SUCCESS"
    prestart_action_col         = 1,            -- 1 = Edit Cup Tracks, 2 = Save Cup settings, 3 = Reset to Cup defaults
    prestart_track_cursor       = 1,            -- 1..(#stages + 1) when in Left Track Management mode
    prestart_track_scroll       = 0,            -- 0-based top visible stage index in Left Panel viewport
    prestart_action_idx         = 1,            -- 1..5 inside TRACK_ACTION_MENU
    prestart_reset_choice       = 2,            -- 1 = Yes, 2 = No (default No for safety)
    prestart_editor             = nil,          -- transient state for EDIT_MAP / EDIT_LAPS / MOVE_MAP
    prestart_save_form          = nil,          -- transient state for SAVE_CUP_FORM
    prestart_save_block_reasons = nil,          -- list of blocking strings for SAVE_BLOCKED
    prestart_save_overwrite     = nil,          -- { choice, scope, cup_name, file_name, save_type } for SAVE_CONFIRM_OVERWRITE
    prestart_save_success       = nil,          -- { cup_name, file_path, timer } for 5s SAVE_SUCCESS box
    point_schemes         = {},
    opt_game_mode       = GameModes.DEFAULT, -- Top-level gamemode ID (currently "Championship")
    opt_cpu_count       = 6,    -- 0 .. (MAX_TOTAL_CARS - player_count)
    opt_laps_override   = 0,    -- 0 = Cup Default (per stage), 1..MAX_LAPS_OVERRIDE = forced
    opt_scheme_idx      = 1,
    opt_pickups                = true,
    opt_player_class_idx       = 1,    -- 1=ANY_CAR, 2=CUP_CLASSES, 3..8=Rookie..Super Pro, 9=Clockwork Carnage, 10+=Custom Classes
    saved_player_class_label   = nil,  -- English label retained from active checkpoint save for Podium _Details.txt
    opt_cpu_class_idx          = 1,    -- 1=CUP_CLASSES, 2=MATCH_PLAYERS, 3=WILDCARD, 4..9=Rookie..Super Pro, 10=Clockwork Carnage, 11+=Custom Classes
    opt_allow_custom           = false,
    opt_cpu_custom_skins       = true, -- false = Stock Only (skin 0), true = Use Custom Skins (randomized 0..max_skin)
    has_superpro_cpu_cars      = false,
    has_clockwork_carnage_cars = false,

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

function App.get_race_game_mode()
    return App.is_single_player and 2 or 15
end

function App.get_entry_gui_id()
    return App.is_single_player and 2 or 20
end

function App.get_min_cpu_count()
    return App.is_single_player and 1 or 0
end

-- Returns RVGL's live race lap count (reflecting any mid-race external mod changes such as Chaos Mode),
-- falling back to App.race_laps if ml.get_race_laps() is unavailable or returns 0.
function App.get_live_race_laps()
    if ml.get_race_laps then
        local live = ml.get_race_laps()
        if type(live) == "number" and live > 0 then
            return live
        end
    end
    return math.max(1, tonumber(App.race_laps) or 1)
end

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
    folder_to_model      = {},
    model_to_name        = {},
    rating_counts_stock  = {},
    rating_counts_all    = {},
    rating_models_stock  = {},
    rating_models_all    = {},
    total_cpu_stock      = 0,
    total_cpu_all        = 0,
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

function CarCatalogCache.read_param_name(raw_folder)
    local path = get_car_parameters_path(raw_folder)
    if not path then return nil end
    local content = ml.read_file(path)
    if not content or content == "" then return nil end
    content = content:gsub("\r\n", "\n"):gsub("\r", "\n")
    for raw_line in content:gmatch("[^\n]+") do
        local line = trim(raw_line)
        if line ~= "" and line:sub(1, 1) ~= ";" then
            local key, rest = line:match("^(%S+)%s+(.+)$")
            if key and string.lower(key) == "name" then
                rest = trim(rest)
                local quoted = rest:match('^"([^"]*)"') or rest:match("^'([^']*)'")
                local val = quoted or trim(rest:gsub(";.*$", ""))
                if val and val ~= "" then
                    return val
                end
            end
        end
    end
    return nil
end

function CarCatalogCache.is_valid_api_name(name)
    if type(name) ~= "string" or name == "" or #name > 64 then
        return false
    end
    -- Reject control bytes or raw memory garbage (>126 bytes that are not valid UTF-8 Polish/Latin text)
    if name:find("[%z\1-\31\127]") then
        return false
    end
    local i, n = 1, #name
    while i <= n do
        local b = name:byte(i)
        if b < 128 then
            i = i + 1
        elseif b >= 194 and b <= 223 and i + 1 <= n then
            local b2 = name:byte(i + 1)
            if b2 < 128 or b2 > 191 then return false end
            i = i + 2
        elseif b >= 224 and b <= 239 and i + 2 <= n then
            local b2, b3 = name:byte(i + 1), name:byte(i + 2)
            if b2 < 128 or b2 > 191 or b3 < 128 or b3 > 191 then return false end
            i = i + 3
        else
            return false
        end
    end
    return name:find("[%w]") ~= nil
end

function CarCatalogCache.get_car_name(model_id, fallback)
    if model_id == nil then return fallback or "Car" end
    local cached = CarCatalogCache.model_to_name[model_id]
    if cached ~= nil then
        return cached
    end

    local resolved = nil
    local raw_folder = ml.get_car_folder_from_model and ml.get_car_folder_from_model(model_id) or nil
    if raw_folder and raw_folder ~= "" then
        resolved = CarCatalogCache.read_param_name(raw_folder)
    end
    if not resolved and ml.get_car_name_from_model then
        local api_name = ml.get_car_name_from_model(model_id)
        if CarCatalogCache.is_valid_api_name(api_name) then
            resolved = trim(api_name)
        end
    end
    if not resolved or resolved == "" then
        resolved = normalize_car_folder(raw_folder) or fallback or ("Car " .. tostring(model_id))
    end

    CarCatalogCache.model_to_name[model_id] = resolved
    return resolved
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
    local folder_to_model      = {}
    local rating_counts_stock  = {}
    local rating_counts_all    = {}
    local rating_models_stock  = {}
    local rating_models_all    = {}
    local total_cpu_stock      = 0
    local total_cpu_all        = 0

    for mid = 0, total_models - 1 do
        local api_rating = ml.get_car_model_rating(mid)
        local is_cpu_sel = (ml.is_car_model_cpu_selectable(mid) == true)
        if is_cpu_sel then
            total_cpu_all = total_cpu_all + 1
            if api_rating ~= nil then
                rating_counts_all[api_rating] = (rating_counts_all[api_rating] or 0) + 1
                local list_all = rating_models_all[api_rating]
                if not list_all then
                    list_all = {}
                    rating_models_all[api_rating] = list_all
                end
                list_all[#list_all + 1] = mid
            end
            if mid <= STOCK_MAX_MODEL_ID then
                total_cpu_stock = total_cpu_stock + 1
                if api_rating ~= nil then
                    rating_counts_stock[api_rating] = (rating_counts_stock[api_rating] or 0) + 1
                    local list_stock = rating_models_stock[api_rating]
                    if not list_stock then
                        list_stock = {}
                        rating_models_stock[api_rating] = list_stock
                    end
                    list_stock[#list_stock + 1] = mid
                end
            end
        end
        if api_rating == 5 and is_cpu_sel then
            has_superpro = true
        end

        local raw_folder  = ml.get_car_folder_from_model and ml.get_car_folder_from_model(mid) or nil
        local norm_folder = normalize_car_folder(raw_folder)
        local is_def_cw   = (norm_folder ~= nil and DEFAULT_CLOCKWORK_FOLDERS[norm_folder] == true)

        if norm_folder and folder_to_model[norm_folder] == nil then
            folder_to_model[norm_folder] = mid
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

    local cw_all = {}
    local cw_all_seen = {}
    for _, mid in ipairs(cw_default) do
        if not cw_all_seen[mid] then
            cw_all_seen[mid] = true
            cw_all[#cw_all + 1] = mid
        end
    end
    for _, mid in ipairs(cw_custom) do
        if not cw_all_seen[mid] then
            cw_all_seen[mid] = true
            cw_all[#cw_all + 1] = mid
        end
    end
    table.sort(cw_all)

    CarCatalogCache.total_models         = total_models
    CarCatalogCache.has_superpro_cpu     = has_superpro
    CarCatalogCache.has_clockwork_rating = has_clockwork_rating
    CarCatalogCache.clockwork_custom     = cw_custom
    CarCatalogCache.clockwork_default    = cw_default
    CarCatalogCache.clockwork_all        = cw_all
    CarCatalogCache.clockwork_set        = cw_set
    CarCatalogCache.folder_to_model      = folder_to_model
    CarCatalogCache.model_to_name        = {}
    CarCatalogCache.rating_counts_stock  = rating_counts_stock
    CarCatalogCache.rating_counts_all    = rating_counts_all
    CarCatalogCache.rating_models_stock  = rating_models_stock
    CarCatalogCache.rating_models_all    = rating_models_all
    CarCatalogCache.total_cpu_stock      = total_cpu_stock
    CarCatalogCache.total_cpu_all        = total_cpu_all

    log_info(string.format(
        "Car catalog scan: total=%d, has_superpro_cpu=%s, clockwork_rating(-221)=%d, default_wincars=%d",
        total_models, tostring(has_superpro), #cw_custom, #cw_default))
    return CarCatalogCache
end

CustomCpuClasses = {
    loaded                    = false,
    LEGACY_FILE_REL           = "mods/" .. DATA_DIR .. "/custom_cpu_classes.txt",
    classes                   = {}, -- ordered list of valid custom class records (at least 1 existing car)
    cup_embedded_class        = nil, -- cup-scoped custom CPU class embedded in a .modcup file
    cup_embedded_player_class = nil, -- cup-scoped custom Player class embedded in a .modcup file
    PLAYER_CLASS_MODES = {
        "ANY_CAR",
        "CUP_CLASSES",
        "RATING_ROOKIE",
        "RATING_AMATEUR",
        "RATING_ADVANCED",
        "RATING_SEMIPRO",
        "RATING_PRO",
        "RATING_SUPERPRO",
        "RATING_CLOCKWORK",
    },
    CLASS_KEYWORDS = {
        ["rookie"]        = { rating = 0, stock_only = false, label = "Rookie" },
        ["amateur"]       = { rating = 1, stock_only = false, label = "Amateur" },
        ["advanced"]      = { rating = 2, stock_only = false, label = "Advanced" },
        ["semi-pro"]      = { rating = 3, stock_only = false, label = "Semi-Pro" },
        ["pro"]           = { rating = 4, stock_only = false, label = "Pro" },
        ["superpro"]      = { rating = 5, stock_only = false, label = "Super Pro" },
        ["rookiestock"]   = { rating = 0, stock_only = true,  label = "Rookie" },
        ["amateurstock"]  = { rating = 1, stock_only = true,  label = "Amateur" },
        ["advancedstock"] = { rating = 2, stock_only = true,  label = "Advanced" },
        ["semi-prostock"] = { rating = 3, stock_only = true,  label = "Semi-Pro" },
        ["prostock"]      = { rating = 4, stock_only = true,  label = "Pro" },
    },
}

-- Shared validator used by both custom_cpu_classes.txt and .modcup [CustomCpuClass]
function CustomCpuClasses.resolve_entries(class_name, raw_entries, is_cup_embedded)
    if not raw_entries or #raw_entries == 0 then
        return nil, {}
    end
    local catalog    = ensure_car_catalog_scanned()
    local folder_map = catalog.folder_to_model or {}

    local valid_models     = {}
    local stock_models     = {}
    local all_names        = {}
    local stock_names      = {}
    local missing_folders  = {}
    local seen_valid_mid   = {}
    local seen_stock_mid   = {}
    local kw_covered_all   = {}
    local kw_covered_stock = {}
    local preview_entries  = {}
    local raw_copy         = {}
    local has_keywords     = false

    for _, raw_entry in ipairs(raw_entries) do
        local entry = normalize_car_folder(raw_entry)
        if entry and entry ~= "" then
            raw_copy[#raw_copy + 1] = entry
            local kw = CustomCpuClasses.CLASS_KEYWORDS[entry]
            if kw then
                has_keywords = true
                local stock_list = (catalog.rating_models_stock and catalog.rating_models_stock[kw.rating]) or {}
                local all_list   = kw.stock_only and stock_list
                    or ((catalog.rating_models_all and catalog.rating_models_all[kw.rating]) or {})

                if #all_list == 0 then
                    missing_folders[#missing_folders + 1] = entry
                else
                    for _, mid in ipairs(all_list) do
                        kw_covered_all[mid] = true
                        if not seen_valid_mid[mid] then
                            seen_valid_mid[mid] = true
                            valid_models[#valid_models + 1] = mid
                        end
                    end
                    for _, mid in ipairs(stock_list) do
                        kw_covered_stock[mid] = true
                        if not seen_stock_mid[mid] then
                            seen_stock_mid[mid] = true
                            stock_models[#stock_models + 1] = mid
                        end
                    end
                    preview_entries[#preview_entries + 1] = {
                        kind       = "keyword",
                        rating     = kw.rating,
                        label      = kw.label,
                        stock_only = kw.stock_only,
                        has_stock  = (#stock_list > 0),
                    }
                end
            else
                local mid = folder_map[entry]
                if mid ~= nil then
                    local cname = CarCatalogCache.get_car_name(mid, entry)
                    local is_stock = (mid <= STOCK_MAX_MODEL_ID)
                    if not seen_valid_mid[mid] then
                        seen_valid_mid[mid] = true
                        valid_models[#valid_models + 1] = mid
                        all_names[#all_names + 1]       = cname
                    end
                    if is_stock and not seen_stock_mid[mid] then
                        seen_stock_mid[mid] = true
                        stock_models[#stock_models + 1] = mid
                        stock_names[#stock_names + 1]   = cname
                    end
                    preview_entries[#preview_entries + 1] = {
                        kind     = "car",
                        mid      = mid,
                        name     = cname,
                        is_stock = is_stock,
                    }
                else
                    missing_folders[#missing_folders + 1] = entry
                end
            end
        end
    end

    if #valid_models == 0 then
        return nil, missing_folders
    end

    local mode_pfx = is_cup_embedded and "CUP_CUSTOM_CLASS:" or "CUSTOM_CLASS:"
    return {
        name             = class_name,
        mode_id          = mode_pfx .. class_name,
        raw_entries      = raw_copy,
        valid_models     = valid_models,
        stock_models     = stock_models,
        all_names        = all_names,
        stock_names      = stock_names,
        missing_folders  = missing_folders,
        has_missing      = (#missing_folders > 0),
        all_custom       = (#stock_models == 0),
        has_keywords     = has_keywords,
        preview_entries  = preview_entries,
        kw_covered_all   = kw_covered_all,
        kw_covered_stock = kw_covered_stock,
        is_cup_embedded  = (is_cup_embedded == true),
    }, missing_folders
end

function CustomCpuClasses.set_cup_embedded_class(def)
    CustomCpuClasses.cup_embedded_class = nil
    if not def or not def.raw_entries or #def.raw_entries == 0 then
        return nil, false, {}
    end
    local cname = (def.name and trim(def.name) ~= "") and trim(def.name) or "Cup Custom Class"
    local resolved, missing_folders = CustomCpuClasses.resolve_entries(cname, def.raw_entries, true)
    if not resolved then
        log_info(string.format(
            "Cup embedded Custom CPU Class '%s' has 0 installed cars (missing: %s); falling back to Cup Classes.",
            cname, table.concat(missing_folders or {}, ", ")))
        return nil, true, missing_folders or {}
    end
    if resolved.has_missing then
        log_info(string.format(
            "Cup embedded Custom CPU Class '%s' has missing cars (%d/%d missing: %s); missing entries will be ignored.",
            cname, #resolved.missing_folders, #resolved.raw_entries, table.concat(resolved.missing_folders, ", ")))
    end
    CustomCpuClasses.cup_embedded_class = resolved
    return resolved, false, resolved.missing_folders or {}
end

function CustomCpuClasses.set_cup_embedded_player_class(def)
    CustomCpuClasses.cup_embedded_player_class = nil
    if not def or not def.raw_entries or #def.raw_entries == 0 then
        return nil, false, {}
    end
    local cname = (def.name and trim(def.name) ~= "") and trim(def.name) or "Cup Player Class"
    local resolved, missing_folders = CustomCpuClasses.resolve_entries(cname, def.raw_entries, true)
    if not resolved then
        log_info(string.format(
            "Cup embedded Custom Player Class '%s' has 0 installed cars (missing: %s); falling back to Any Car.",
            cname, table.concat(missing_folders or {}, ", ")))
        return nil, true, missing_folders or {}
    end
    if resolved.has_missing then
        log_info(string.format(
            "Cup embedded Custom Player Class '%s' has missing cars (%d/%d missing: %s); missing entries will be ignored.",
            cname, #resolved.missing_folders, #resolved.raw_entries, table.concat(resolved.missing_folders, ", ")))
    end
    CustomCpuClasses.cup_embedded_player_class = resolved
    return resolved, false, resolved.missing_folders or {}
end

function CustomCpuClasses.get_player_embedded_idx()
    if CustomCpuClasses.cup_embedded_player_class ~= nil then
        return #CustomCpuClasses.PLAYER_CLASS_MODES + #CustomCpuClasses.classes + 1
    end
    return nil
end

function CustomCpuClasses.is_player_embedded_idx(idx)
    local emb_idx = CustomCpuClasses.get_player_embedded_idx()
    return emb_idx ~= nil and tonumber(idx) == emb_idx
end

function CustomCpuClasses.get_embedded_idx()
    if CustomCpuClasses.cup_embedded_class ~= nil then
        return #CPU_CLASS_MODES + #CustomCpuClasses.classes + 1
    end
    return nil
end

function CustomCpuClasses.is_embedded_idx(idx)
    local emb_idx = CustomCpuClasses.get_embedded_idx()
    return emb_idx ~= nil and tonumber(idx) == emb_idx
end

function CustomCpuClasses.parse_entries_from_line(raw_line)
    -- Strip inline comments (#, ;, --)
    local line = tostring(raw_line or "")
    line = line:gsub("#.*$", ""):gsub(";.*$", ""):gsub("%-%-.*$", "")
    line = trim(line)
    if line == "" then return {} end

    local tokens = {}
    if line:find(",", 1, true) then
        for part in line:gmatch("[^,]+") do
            tokens[#tokens + 1] = trim(part)
        end
    else
        tokens[1] = line
    end

    local out = {}
    for _, tok in ipairs(tokens) do
        local unquoted = tok:match('^"(.*)"$') or tok:match("^'(.*)'$") or tok
        unquoted = trim(unquoted)
        if unquoted ~= "" then
            local norm = normalize_car_folder(unquoted)
            if norm and norm ~= "" then
                out[#out + 1] = norm
            end
        end
    end
    return out
end

function CustomCpuClasses.load_once()
    if CustomCpuClasses.loaded then
        return CustomCpuClasses.classes
    end

    local total_models = (ml.get_total_car_models_count and ml.get_total_car_models_count()) or 0
    if total_models <= 0 then
        -- RVGL has not loaded the car catalog yet; wait until cars are available
        return CustomCpuClasses.classes
    end

    local catalog = ensure_car_catalog_scanned()
    local folder_map = catalog.folder_to_model or {}

    CustomCpuClasses.classes = {}
    CustomCpuClasses.loaded  = true

    local src_rel = nil
    if ml.file_exists(CUSTOM_CAR_CLASSES_REL) then
        src_rel = CUSTOM_CAR_CLASSES_REL
    elseif ml.file_exists(CustomCpuClasses.LEGACY_FILE_REL) then
        src_rel = CustomCpuClasses.LEGACY_FILE_REL
        log_info(string.format(
            "NOTE: Using legacy '%s' because '%s' was not found. Please rename it to custom_car_classes.txt.",
            CustomCpuClasses.LEGACY_FILE_REL, CUSTOM_CAR_CLASSES_REL))
    else
        return CustomCpuClasses.classes
    end

    local text = ml.read_file(src_rel)
    if not text or trim(text) == "" then
        return CustomCpuClasses.classes
    end

    -- Strip optional UTF-8 BOM
    if text:sub(1, 3) == "\239\187\191" then
        text = text:sub(4)
    end
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")

    local raw_sections = {}
    local current = nil
    for raw in text:gmatch("[^\n]+") do
        local line = trim(raw)
        if line ~= "" and line:sub(1, 1) ~= "#" and line:sub(1, 1) ~= ";" and line:sub(1, 2) ~= "--" then
            local sec_name, sec_tail = line:match("^%[%s*([^%]]-)%s*%](.*)$")
            local tail_trim = sec_tail and trim(sec_tail) or ""
            local valid_sec = (sec_name ~= nil)
                and (tail_trim == "" or tail_trim:sub(1, 1) == "#" or tail_trim:sub(1, 1) == ";" or tail_trim:sub(1, 2) == "--")
            if valid_sec then
                local cname = trim(sec_name)
                if cname ~= "" then
                    current = { name = cname, folders = {}, seen = {} }
                    raw_sections[#raw_sections + 1] = current
                else
                    current = nil
                end
            elseif current then
                local entries = CustomCpuClasses.parse_entries_from_line(line)
                for _, folder in ipairs(entries) do
                    if not current.seen[folder] then
                        current.seen[folder] = true
                        current.folders[#current.folders + 1] = folder
                    end
                end
            end
        end
    end

    local partial_count = 0
    local skipped_count = 0
    for _, sec in ipairs(raw_sections) do
        if #sec.folders == 0 then
            skipped_count = skipped_count + 1
            log_info(string.format("Custom Car Class '%s' skipped (no car entries listed in %s).", sec.name, src_rel))
        else
            local resolved, missing_folders = CustomCpuClasses.resolve_entries(sec.name, sec.folders, false)
            if not resolved then
                skipped_count = skipped_count + 1
                log_info(string.format(
                    "Custom Car Class '%s' skipped (all %d listed cars missing: %s).",
                    sec.name, #(missing_folders or {}), table.concat(missing_folders or {}, ", ")))
            else
                if resolved.has_missing then
                    partial_count = partial_count + 1
                    log_info(string.format(
                        "Custom Car Class '%s' has missing cars (%d/%d missing: %s); missing entries will be ignored.",
                        sec.name, #resolved.missing_folders, #sec.folders, table.concat(resolved.missing_folders, ", ")))
                end
                CustomCpuClasses.classes[#CustomCpuClasses.classes + 1] = resolved
            end
        end
    end

    log_info(string.format(
        "Loaded %s: %d active custom car class(es) (%d with missing cars, %d skipped).",
        src_rel, #CustomCpuClasses.classes, partial_count, skipped_count))
    return CustomCpuClasses.classes
end

function CustomCpuClasses.get_by_idx(idx)
    local v = tonumber(idx)
    if not v then return nil end
    local iv = math.floor(v)
    local ci = iv - #CPU_CLASS_MODES
    if ci >= 1 and ci <= #CustomCpuClasses.classes then
        return CustomCpuClasses.classes[ci]
    end
    if CustomCpuClasses.cup_embedded_class ~= nil and iv == (#CPU_CLASS_MODES + #CustomCpuClasses.classes + 1) then
        return CustomCpuClasses.cup_embedded_class
    end
    return nil
end

function CustomCpuClasses.get_mode_id(idx)
    local custom = CustomCpuClasses.get_by_idx(idx)
    if custom then return custom.mode_id end
    return CPU_CLASS_MODES[idx] or "CUP_CLASSES"
end

function CustomCpuClasses.get_active_pool(custom_cls, allow_custom)
    if not custom_cls then return {}, {} end
    if custom_cls.all_custom or allow_custom == true then
        return custom_cls.valid_models, custom_cls.all_names
    end
    return custom_cls.stock_models, custom_cls.stock_names
end

function CustomCpuClasses.find_idx_by_mode(mode_name)
    if not mode_name or mode_name == "" then return nil end
    for i = 1, #CPU_CLASS_MODES do
        if CPU_CLASS_MODES[i] == mode_name then
            return i
        end
    end
    -- Backward-compatibility mapping for legacy saved built-in modes moved to custom_cpu_classes.txt
    local target_name = nil
    if mode_name:sub(1, 13) == "CUSTOM_CLASS:" then
        target_name = mode_name:sub(14)
    elseif mode_name == "RATING_UFO" then
        target_name = "Ufo"
    elseif mode_name == "RATING_TROLLEY" then
        target_name = "Trolley"
    end
    if target_name and target_name ~= "" then
        for ci = 1, #CustomCpuClasses.classes do
            if CustomCpuClasses.classes[ci].name == target_name then
                return #CPU_CLASS_MODES + ci
            end
        end
        local lower_target = string.lower(target_name)
        for ci = 1, #CustomCpuClasses.classes do
            if string.lower(CustomCpuClasses.classes[ci].name or "") == lower_target then
                return #CPU_CLASS_MODES + ci
            end
        end
    end
    return nil
end

function CustomCpuClasses.get_display_name(idx)
    local custom = CustomCpuClasses.get_by_idx(idx)
    if custom then
        if custom.is_cup_embedded then
            local lower_n = string.lower(custom.name or "")
            for _, fc in ipairs(CustomCpuClasses.classes) do
                if string.lower(fc.name or "") == lower_n then
                    return Locale.t("cup_embedded_class_suffix", custom.name)
                end
            end
        end
        return custom.name
    end
    local builtin_keys = {
        "cls_cup",
        "cls_players",
        "cls_player_class",
        "cls_wildcard",
        "cls_rookie",
        "cls_amateur",
        "cls_advanced",
        "cls_semipro",
        "cls_pro",
        "cls_superpro",
        "cls_clockwork",
    }
    local key = builtin_keys[idx] or builtin_keys[1]
    return Locale.t(key)
end

-- Resolves effective CPU class mode, custom class record (if any), and whether CPU Car Pool must be forced to Stock + Custom.
-- When CPU Car Class is MATCH_PLAYER_CLASS, mirrors the active Player Car Class (ANY_CAR -> WILDCARD).
function CustomCpuClasses.resolve_effective_cpu_class(cpu_idx, player_idx)
    local custom_cls = CustomCpuClasses.get_by_idx(cpu_idx)
    local class_mode = CustomCpuClasses.get_mode_id(cpu_idx)
    if class_mode == "MATCH_PLAYER_CLASS" then
        local p_custom = CustomCpuClasses.get_player_by_idx(player_idx)
        if p_custom then
            return p_custom.mode_id, p_custom, (p_custom.all_custom == true)
        end
        local p_mode = CustomCpuClasses.get_player_mode_id(player_idx)
        if p_mode == "ANY_CAR" then
            return "WILDCARD", nil, false
        elseif p_mode == "RATING_SUPERPRO" then
            return "RATING_SUPERPRO", nil, true
        else
            return p_mode, nil, false
        end
    end
    return class_mode, custom_cls, (custom_cls ~= nil and custom_cls.all_custom == true)
end

-- ====================================================================================================
-- PLAYER CAR CLASS HELPERS (shared custom_car_classes.txt + cup-embedded [CustomPlayerClass])
-- ====================================================================================================

function CustomCpuClasses.get_player_by_idx(idx)
    local v = tonumber(idx)
    if not v then return nil end
    local iv = math.floor(v)
    local base_n = #CustomCpuClasses.PLAYER_CLASS_MODES
    local ci = iv - base_n
    if ci >= 1 and ci <= #CustomCpuClasses.classes then
        return CustomCpuClasses.classes[ci]
    end
    if CustomCpuClasses.cup_embedded_player_class ~= nil and iv == (base_n + #CustomCpuClasses.classes + 1) then
        return CustomCpuClasses.cup_embedded_player_class
    end
    return nil
end

function CustomCpuClasses.get_player_mode_id(idx)
    local custom = CustomCpuClasses.get_player_by_idx(idx)
    if custom then return custom.mode_id end
    return CustomCpuClasses.PLAYER_CLASS_MODES[idx] or "ANY_CAR"
end

function CustomCpuClasses.find_player_idx_by_mode(mode_name)
    if not mode_name or mode_name == "" then return nil end
    if mode_name == "WILDCARD" then return 1 end
    local pmodes = CustomCpuClasses.PLAYER_CLASS_MODES
    for i = 1, #pmodes do
        if pmodes[i] == mode_name then
            return i
        end
    end
    local target_name = nil
    if mode_name:sub(1, 13) == "CUSTOM_CLASS:" then
        target_name = mode_name:sub(14)
    elseif mode_name:sub(1, 17) == "CUP_CUSTOM_CLASS:" then
        target_name = mode_name:sub(18)
        local emb = CustomCpuClasses.cup_embedded_player_class
        if emb and string.lower(emb.name or "") == string.lower(target_name) then
            return CustomCpuClasses.get_player_embedded_idx()
        end
    end
    if target_name and target_name ~= "" then
        local base_n = #pmodes
        for ci = 1, #CustomCpuClasses.classes do
            if CustomCpuClasses.classes[ci].name == target_name then
                return base_n + ci
            end
        end
        local lower_target = string.lower(target_name)
        for ci = 1, #CustomCpuClasses.classes do
            if string.lower(CustomCpuClasses.classes[ci].name or "") == lower_target then
                return base_n + ci
            end
        end
    end
    return nil
end

function CustomCpuClasses.get_player_display_name(idx)
    local custom = CustomCpuClasses.get_player_by_idx(idx)
    if custom then
        if custom.is_cup_embedded then
            local lower_n = string.lower(custom.name or "")
            for _, fc in ipairs(CustomCpuClasses.classes) do
                if string.lower(fc.name or "") == lower_n then
                    return Locale.t("cup_embedded_class_suffix", custom.name)
                end
            end
        end
        return custom.name
    end
    local builtin_keys = {
        "cls_any_car",
        "cls_cup",
        "cls_rookie",
        "cls_amateur",
        "cls_advanced",
        "cls_semipro",
        "cls_pro",
        "cls_superpro",
        "cls_clockwork",
    }
    local key = builtin_keys[idx] or builtin_keys[1]
    return Locale.t(key)
end

function CustomCpuClasses.get_player_english_label(idx)
    local custom = CustomCpuClasses.get_player_by_idx(idx)
    if custom then
        return tostring(custom.name or "Custom"):gsub("{%x%x%x%x%x%x}", "")
    end
    local names = {
        [1] = "Any Car",
        [2] = "Cup Classes",
        [3] = "Rookie",
        [4] = "Amateur",
        [5] = "Advanced",
        [6] = "Semi-Pro",
        [7] = "Pro",
        [8] = "Super Pro",
        [9] = "Clockwork Carnage",
    }
    return names[idx] or names[1]
end

function CustomCpuClasses.has_cup_classes(cup)
    if not cup or not cup.classes then return false end
    for r = 1, 6 do
        if (tonumber(cup.classes[r]) or 0) > 0 then
            return true
        end
    end
    return false
end

function CustomCpuClasses.get_available_player_class_indices(cup)
    local catalog = ensure_car_catalog_scanned()
    local list = { 1 } -- ANY_CAR always first
    if CustomCpuClasses.has_cup_classes(cup) then
        list[#list + 1] = 2 -- CUP_CLASSES
    end
    list[#list + 1] = 3 -- RATING_ROOKIE
    list[#list + 1] = 4 -- RATING_AMATEUR
    list[#list + 1] = 5 -- RATING_ADVANCED
    list[#list + 1] = 6 -- RATING_SEMIPRO
    list[#list + 1] = 7 -- RATING_PRO
    if catalog.has_superpro_cpu then
        list[#list + 1] = 8 -- RATING_SUPERPRO
    end
    if catalog.has_clockwork_rating and #(catalog.clockwork_all or {}) > 0 then
        list[#list + 1] = 9 -- RATING_CLOCKWORK
    end
    local base_count = #CustomCpuClasses.PLAYER_CLASS_MODES
    local emb_idx = CustomCpuClasses.get_player_embedded_idx()
    if emb_idx then
        list[#list + 1] = emb_idx
    end
    for ci = 1, #CustomCpuClasses.classes do
        list[#list + 1] = base_count + ci
    end
    return list
end

function CustomCpuClasses.sanitize_player_class_idx(idx, cup)
    local v = tonumber(idx)
    if not v then return 1 end
    v = math.floor(v)
    local avail = CustomCpuClasses.get_available_player_class_indices(cup)
    for _, a in ipairs(avail) do
        if a == v then return v end
    end
    if v == 8 then
        return 7 -- Super Pro unavailable -> fall back to Pro
    end
    return 1 -- Default back to Any Car
end

-- Returns { unrestricted, models, model_set, label, range_summary, has_missing, missing_folders }
function CustomCpuClasses.get_player_allowed_pool(idx, cup)
    local catalog = ensure_car_catalog_scanned()
    local custom = CustomCpuClasses.get_player_by_idx(idx)
    if custom then
        local models = {}
        local model_set = {}
        for _, mid in ipairs(custom.valid_models or {}) do
            if not model_set[mid] then
                model_set[mid] = true
                models[#models + 1] = mid
            end
        end
        table.sort(models)

        local summary_parts = {}
        if custom.has_keywords and custom.preview_entries then
            local kw_cov = custom.kw_covered_all or {}
            for _, pe in ipairs(custom.preview_entries) do
                if pe.kind == "keyword" then
                    if pe.stock_only then
                        summary_parts[#summary_parts + 1] = Locale.t("cpu_pool_stock_tag", pe.label)
                    else
                        summary_parts[#summary_parts + 1] = Locale.t("cpu_pool_class_one", pe.label)
                    end
                elseif pe.kind == "car" then
                    if not kw_cov[pe.mid] then
                        summary_parts[#summary_parts + 1] = pe.name
                    end
                end
            end
        else
            for _, cname in ipairs(custom.all_names or {}) do
                summary_parts[#summary_parts + 1] = cname
            end
        end
        local range_summary = (#summary_parts > 0) and table.concat(summary_parts, ", ") or (custom.name or "")
        return {
            unrestricted    = false,
            models          = models,
            model_set       = model_set,
            label           = CustomCpuClasses.get_player_display_name(idx),
            range_summary   = range_summary,
            has_missing     = (custom.has_missing == true),
            missing_folders = custom.missing_folders or {},
        }
    end

    local mode = CustomCpuClasses.PLAYER_CLASS_MODES[idx] or "ANY_CAR"
    if mode == "ANY_CAR" then
        return {
            unrestricted    = true,
            models          = {},
            model_set       = nil,
            label           = Locale.t("cls_any_car"),
            range_summary   = Locale.t("cls_any_car"),
            has_missing     = false,
            missing_folders = {},
        }
    end

    local models = {}
    local model_set = {}
    local function add_list(list)
        if not list then return end
        for _, mid in ipairs(list) do
            if not model_set[mid] then
                model_set[mid] = true
                models[#models + 1] = mid
            end
        end
    end

    local forced_r = FORCED_CLASS_RATING[mode]
    local range_summary = CustomCpuClasses.get_player_display_name(idx)
    if forced_r ~= nil then
        add_list(catalog.rating_models_all and catalog.rating_models_all[forced_r])
        range_summary = Locale.t("cpu_pool_class_one", RATING_NAMES[forced_r] or range_summary)
    elseif mode == "RATING_CLOCKWORK" then
        add_list(catalog.clockwork_all)
        range_summary = Locale.t("cpu_pool_class_one", Locale.t("cls_clockwork"))
    elseif mode == "CUP_CLASSES" then
        if CustomCpuClasses.has_cup_classes(cup) then
            local rnames = {}
            for r = 1, 6 do
                if (tonumber(cup.classes[r]) or 0) > 0 then
                    local rating_id = r - 1
                    add_list(catalog.rating_models_all and catalog.rating_models_all[rating_id])
                    rnames[#rnames + 1] = RATING_NAMES[rating_id] or tostring(rating_id)
                end
            end
            if #rnames == 1 then
                range_summary = Locale.t("cpu_pool_class_one", rnames[1])
            elseif #rnames > 1 then
                range_summary = Locale.t("cpu_pool_class_many", table.concat(rnames, ", "))
            end
        else
            return {
                unrestricted    = true,
                models          = {},
                model_set       = nil,
                label           = Locale.t("cls_any_car"),
                range_summary   = Locale.t("cls_any_car"),
                has_missing     = false,
                missing_folders = {},
            }
        end
    end

    table.sort(models)
    return {
        unrestricted    = false,
        models          = models,
        model_set       = model_set,
        label           = CustomCpuClasses.get_player_display_name(idx),
        range_summary   = range_summary,
        has_missing     = false,
        missing_folders = {},
    }
end

function CustomCpuClasses.validate_human_players(human_players, idx, cup)
    local pool = CustomCpuClasses.get_player_allowed_pool(idx, cup)
    if pool.unrestricted or not pool.model_set then
        return true, {}, pool
    end
    local mismatched = {}
    for _, hp in ipairs(human_players or {}) do
        if hp and hp.model_id ~= nil and not pool.model_set[hp.model_id] then
            mismatched[#mismatched + 1] = {
                player_id = hp.player_id or 1,
                name      = hp.name or ("Player " .. tostring(hp.player_id or 1)),
                model_id  = hp.model_id,
                car_name  = CarCatalogCache.get_car_name(hp.model_id, "Car"),
            }
        end
    end
    return (#mismatched == 0), mismatched, pool
end

-- Evaluates a parsed cup's PlayerCarClass status for SELECT_CUP metadata & missing-car modals
function CustomCpuClasses.evaluate_cup_player_class(cup)
    local mode = (cup and cup.player_class_mode) or "ANY_CAR"
    if mode == "ANY_CAR" or mode == "WILDCARD" then
        return {
            restricted    = false,
            status        = "ok",
            label         = Locale.t("cls_any_car"),
            missing_names = {},
        }
    end

    local catalog = ensure_car_catalog_scanned()
    if mode == "CUSTOM" and cup and cup.custom_player_class_def then
        local def = cup.custom_player_class_def
        local cname = (def.name and trim(def.name) ~= "") and trim(def.name) or "Cup Player Class"
        local resolved, missing_folders = CustomCpuClasses.resolve_entries(cname, def.raw_entries, true)
        if not resolved then
            return {
                restricted    = true,
                status        = "all_missing",
                label         = cname,
                missing_names = missing_folders or def.raw_entries or {},
            }
        elseif resolved.has_missing then
            return {
                restricted    = true,
                status        = "partial_missing",
                label         = cname,
                missing_names = resolved.missing_folders or {},
            }
        else
            return {
                restricted    = true,
                status        = "ok",
                label         = cname,
                missing_names = {},
            }
        end
    end

    if mode == "CUP_CLASSES" then
        if not CustomCpuClasses.has_cup_classes(cup) then
            return {
                restricted    = false,
                status        = "ok",
                label         = Locale.t("cls_any_car"),
                missing_names = {},
            }
        end
        local total = 0
        local missing_r = {}
        for r = 1, 6 do
            if (tonumber(cup.classes[r]) or 0) > 0 then
                local rid = r - 1
                local list = catalog.rating_models_all and catalog.rating_models_all[rid] or {}
                if #list > 0 then
                    total = total + #list
                else
                    missing_r[#missing_r + 1] = RATING_NAMES[rid] or tostring(rid)
                end
            end
        end
        if total == 0 then
            return {
                restricted    = true,
                status        = "all_missing",
                label         = Locale.t("cls_cup"),
                missing_names = missing_r,
            }
        elseif #missing_r > 0 then
            return {
                restricted    = true,
                status        = "partial_missing",
                label         = Locale.t("cls_cup"),
                missing_names = missing_r,
            }
        end
        return {
            restricted    = true,
            status        = "ok",
            label         = Locale.t("cls_cup"),
            missing_names = {},
        }
    end

    if mode == "RATING_CLOCKWORK" then
        local ok = (catalog.has_clockwork_rating == true and #(catalog.clockwork_all or {}) > 0)
        return {
            restricted    = true,
            status        = ok and "ok" or "all_missing",
            label         = Locale.t("cls_clockwork"),
            missing_names = ok and {} or { Locale.t("cls_clockwork") },
        }
    end

    local forced_r = FORCED_CLASS_RATING[mode]
    if forced_r ~= nil then
        local list = catalog.rating_models_all and catalog.rating_models_all[forced_r] or {}
        local lbl = RATING_NAMES[forced_r] or mode
        local ok = (#list > 0)
        return {
            restricted    = true,
            status        = ok and "ok" or "all_missing",
            label         = lbl,
            missing_names = ok and {} or { lbl },
        }
    end

    return {
        restricted    = false,
        status        = "ok",
        label         = Locale.t("cls_any_car"),
        missing_names = {},
    }
end

local function is_superpro_class_available()
    return App.opt_allow_custom == true and App.has_superpro_cpu_cars == true
end

local function is_clockwork_class_available()
    return App.has_clockwork_carnage_cars == true
end

local function get_available_cpu_class_indices()
    local list = { 1, 2, 3, 4, 5, 6, 7, 8, 9 }
    if is_superpro_class_available() then
        list[#list + 1] = 10
    end
    if is_clockwork_class_available() then
        list[#list + 1] = 11
    end
    local base_count = #CPU_CLASS_MODES
    local emb_idx = CustomCpuClasses.get_embedded_idx()
    if emb_idx then
        list[#list + 1] = emb_idx
    end
    for ci = 1, #CustomCpuClasses.classes do
        list[#list + 1] = base_count + ci
    end
    return list
end

local function sanitize_cpu_class_idx(idx)
    local v = tonumber(idx)
    if not v then return 1 end
    v = math.floor(v)
    local max_idx = #CPU_CLASS_MODES + #CustomCpuClasses.classes + (CustomCpuClasses.cup_embedded_class and 1 or 0)
    if v < 1 or v > max_idx then return 1 end
    if v == 10 and not is_superpro_class_available() then
        return 9 -- Fall back Super Pro -> Pro when Stock Only or no Super Pro CPU cars
    elseif v == 11 and not is_clockwork_class_available() then
        return 1 -- Fall back to Cup Classes when Clockwork Carnage pool is unavailable
    end
    return v
end

local function get_car_model_max_skin_id(model_id)
    if model_id == nil or not ml.get_car_model_total_skins then return 0 end
    local total_alt = tonumber(ml.get_car_model_total_skins(model_id))
    if not total_alt or total_alt < 0 then return 0 end
    return math.floor(total_alt)
end

local function sanitize_car_skin_id(model_id, skin_id, log_context)
    local sid = tonumber(skin_id)
    if not sid then return 0 end
    sid = math.floor(sid)
    if sid <= 0 then return 0 end
    local max_skin = get_car_model_max_skin_id(model_id)
    if sid > max_skin then
        if log_context then
            log_info(string.format(
                "Skin ID %d unavailable for model %s (max=%d, %s); falling back to default skin 0.",
                sid, tostring(model_id), max_skin, tostring(log_context)))
        end
        return 0
    end
    return sid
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
    local used_skins_by_model = {}

    -- Human slots 1..player_count
    for i = 1, App.player_count do
        local hp = App.human_players[i] or { player_id = i, name = "Player " .. tostring(i), model_id = 0, skin_id = 0 }
        local mid = hp.model_id or 0
        local sid = sanitize_car_skin_id(mid, hp.skin_id or 0, "human P" .. tostring(i))
        used_models[mid] = true
        used_skins_by_model[mid] = used_skins_by_model[mid] or {}
        used_skins_by_model[mid][sid] = true
        roster[#roster + 1] = {
            slot       = i,
            car_id     = i - 1,
            is_human   = true,
            player_id  = i,
            name       = (hp.name and hp.name ~= "") and hp.name or ("Player " .. tostring(i)),
            model_id   = mid,
            skin_id    = sid,
            points     = 0,
            wins       = 0,
            best_place = 99,
            last_place = 99,
        }
    end

    local min_cpu   = App.get_min_cpu_count()
    local cpu_count = clamp(App.opt_cpu_count or 0, min_cpu, math.max(min_cpu, MAX_TOTAL_CARS - App.player_count))
    if cpu_count > 0 and total_models > 0 then
        local catalog      = ensure_car_catalog_scanned()
        CustomCpuClasses.load_once()
        local allow_custom = App.opt_allow_custom == true
        local class_mode, custom_cls, force_custom_pool =
            CustomCpuClasses.resolve_effective_cpu_class(App.opt_cpu_class_idx, App.opt_player_class_idx)
        if force_custom_pool then
            allow_custom = true
        end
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
        elseif custom_cls ~= nil then
            local pool_models = CustomCpuClasses.get_active_pool(custom_cls, allow_custom)
            if #pool_models > 0 then
                forced_pool = {}
                for _, mid in ipairs(pool_models) do
                    forced_pool[#forced_pool + 1] = mid
                end
                forced_pool_label = custom_cls.name
                strict_rating = true
            end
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
                -- Forced special pool (Clockwork Carnage / Custom CPU Class), ignoring CPUSelectable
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

        local function pick_cpu_skin(mid)
            if not App.opt_cpu_custom_skins then
                return 0
            end
            local max_skin = get_car_model_max_skin_id(mid)
            if max_skin <= 0 then
                return 0
            end
            used_skins_by_model[mid] = used_skins_by_model[mid] or {}
            local used_map = used_skins_by_model[mid]
            local unused = {}
            for s = 0, max_skin do
                if not used_map[s] then
                    unused[#unused + 1] = s
                end
            end
            local chosen
            if #unused > 0 then
                chosen = unused[math.random(1, #unused)]
            else
                chosen = math.random(0, max_skin)
            end
            used_map[chosen] = true
            return chosen
        end

        local name_counts = {}
        local chosen_summary = {}
        for i = 1, cpu_count do
            local slot = App.player_count + i
            local mid  = pick_cpu_model(targets[i] or -1)
            local sid  = pick_cpu_skin(mid)
            local base_name = CarCatalogCache.get_car_name(mid, "CPU " .. tostring(i))
            name_counts[base_name] = (name_counts[base_name] or 0) + 1
            local display_name = base_name
            if name_counts[base_name] > 1 then
                display_name = base_name .. " #" .. tostring(name_counts[base_name])
            end
            local picked_r = ml.get_car_model_rating(mid)
            local r_label = forced_pool_label
                or ((picked_r and RATING_NAMES[picked_r]) or tostring(picked_r))
            local skin_tag = (sid > 0) and (",skin=" .. tostring(sid)) or ""
            chosen_summary[#chosen_summary + 1] = string.format("%s[%s%s]", display_name, r_label, skin_tag)

            roster[#roster + 1] = {
                slot       = slot,
                car_id     = slot - 1,
                is_human   = false,
                player_id  = 0,
                name       = display_name,
                model_id   = mid,
                skin_id    = sid,
                points     = 0,
                wins       = 0,
                best_place = 99,
                last_place = 99,
            }
        end
        log_info(string.format("Built CPU roster (mode=%s, allow_custom=%s, custom_skins=%s, strict=%s, count=%d): %s",
            class_mode, tostring(allow_custom), tostring(App.opt_cpu_custom_skins == true), tostring(strict_rating), cpu_count, table.concat(chosen_summary, ", ")))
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
            local safe_skin = sanitize_car_skin_id(entry.model_id, entry.skin_id or 0, "spawn " .. tostring(entry.name))
            entry.skin_id = safe_skin
            local new_cid = ml.spawn_car(entry.model_id, safe_skin, s.x, s.y, s.z)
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
            local safe_skin = sanitize_car_skin_id(entry.model_id, entry.skin_id or 0, "race " .. tostring(entry.name))
            entry.skin_id = safe_skin
            if cur_skin ~= safe_skin then
                ml.set_car_skin(cid, safe_skin)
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

Persistence.SAVES_SUBDIR = DATA_DIR .. "/saves"
Persistence.SAVES_REL    = "mods/" .. DATA_DIR .. "/saves"

-- Ensures mods/<DATA_DIR>/saves/ exists before writing championship or future progress saves.
function Persistence.ensure_saves_dir()
    ml.create_dir(DATA_DIR)
    ml.create_dir(Persistence.SAVES_SUBDIR)
end

-- Returns (rel_under_mods, rel_under_gamedir) for any file inside mods/<DATA_DIR>/saves/.
-- Shared helper for active championship saves and future progress saves (e.g. progress_<profile>.txt).
function Persistence.get_save_file_paths(filename)
    local rel_under_mods = Persistence.SAVES_SUBDIR .. "/" .. filename
    return rel_under_mods, "mods/" .. rel_under_mods
end

function Persistence.get_profile_tag()
    local profile = ml.get_current_profile_name()
    if not profile or profile == "" then profile = "default" end
    return sanitize_filename(profile)
end

-- Shared GameMode validator for active championship saves and all future progress save types.
-- Missing/empty values default to GameModes.DEFAULT ("Championship"); unrecognized values log a warning and return nil.
function Persistence.validate_game_mode(raw, context_label)
    local resolved = GameModes.resolve(raw, true)
    if not resolved then
        log_info(string.format("Ignoring save '%s': unsupported game_mode '%s'",
            tostring(context_label or "unknown"), tostring(raw)))
        return nil
    end
    return resolved
end

local function get_save_rel_under_mods(is_sp)
    local sp = (is_sp == nil) and (App.is_single_player == true) or (is_sp == true)
    local prefix = sp and "cup_sp_" or "cup_ss_"
    local rel_under_mods = Persistence.get_save_file_paths(prefix .. Persistence.get_profile_tag() .. ".txt")
    return rel_under_mods
end

local function esc_field(s)
    return tostring(s or ""):gsub("[|\r\n]", " ")
end

function Persistence.save()
    if #App.stages == 0 or #App.roster == 0 then return false end
    Persistence.ensure_saves_dir()
    local lines = {
        "version=" .. tostring(SAVE_VERSION),
        "game_mode=" .. esc_field(GameModes.resolve(App.opt_game_mode, true) or GameModes.DEFAULT),
        "profile=" .. esc_field(ml.get_current_profile_name() or "default"),
        "cup_id=" .. tostring(App.selected_cup_id or 0),
        "cup_folder=" .. esc_field(App.cup_folder),
        "cup_name=" .. esc_field(App.cup_name),
        "stage_index=" .. tostring(App.stage_index),
        "is_single_player=" .. tostring(App.is_single_player == true),
        "player_count=" .. tostring(App.player_count),
        "difficulty=" .. tostring(App.difficulty),
        "pickups=" .. tostring(App.opt_pickups == true),
        "laps_override=" .. tostring(App.opt_laps_override or 0),
        "point_scheme_name=" .. esc_field(App.point_scheme_name),
        "player_class_mode=" .. esc_field(CustomCpuClasses.get_player_mode_id(App.opt_player_class_idx or 1)),
        "player_class_label=" .. esc_field(App.saved_player_class_label or CustomCpuClasses.get_player_english_label(App.opt_player_class_idx or 1)),
        "cpu_class_idx=" .. tostring(App.opt_cpu_class_idx or 1),
        "cpu_class_mode=" .. esc_field(CustomCpuClasses.get_mode_id(App.opt_cpu_class_idx or 1)),
        "allow_custom=" .. tostring(App.opt_allow_custom == true),
        "cpu_custom_skins=" .. tostring(App.opt_cpu_custom_skins ~= false),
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

    local save_rel = get_save_rel_under_mods(App.is_single_player)
    local ok = ml.write_file(save_rel, table.concat(lines, "\n"), false)
    if ok then
        log_info(string.format("Saved %s championship progress to mods/%s (Stage %d/%d)",
            App.is_single_player and "Single-Player" or "Split-Screen", save_rel, App.stage_index, #App.stages))
    end
    return ok
end

function Persistence.clear(is_sp)
    local rel = get_save_rel_under_mods(is_sp)
    if ml.file_exists("mods/" .. rel) then
        ml.write_file(rel, "", false)
    end
    App.pending_save = nil
end

function Persistence.load(is_sp)
    local want_sp = (is_sp == nil) and (App.is_single_player == true) or (is_sp == true)
    local rel = get_save_rel_under_mods(want_sp)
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
                local mid = tonumber(p[6]) or 0
                local rname = p[5] or "Racer"
                local sid = sanitize_car_skin_id(mid, tonumber(p[7]) or 0, "save " .. tostring(rname))
                roster[#roster + 1] = {
                    slot       = tonumber(p[1]) or (#roster + 1),
                    car_id     = tonumber(p[2]) or #roster,
                    is_human   = (p[3] == "true"),
                    player_id  = tonumber(p[4]) or 0,
                    name       = rname,
                    model_id   = mid,
                    skin_id    = sid,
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
    local valid_pcount = want_sp and (pcount == 1) or (pcount >= 2 and pcount <= 4)
    local valid_game_mode = Persistence.validate_game_mode(kv.game_mode, full)
    if ver ~= SAVE_VERSION or not valid_game_mode or #stages == 0 or #roster == 0 or stage_idx > #stages or not valid_pcount then
        return nil
    end

    local pts = parse_int_list(kv.active_points)
    if #pts == 0 then pts = { 10, 6, 4, 3, 2, 1 } end

    CustomCpuClasses.load_once()
    local loaded_cls_idx = kv.cpu_class_mode and CustomCpuClasses.find_idx_by_mode(kv.cpu_class_mode) or nil
    if not loaded_cls_idx then
        local max_cls = #CPU_CLASS_MODES + #CustomCpuClasses.classes
        loaded_cls_idx = clamp(tonumber(kv.cpu_class_idx) or 1, 1, max_cls)
    end
    local loaded_pcls_idx = (kv.player_class_mode and CustomCpuClasses.find_player_idx_by_mode(kv.player_class_mode)) or 1
    local loaded_pcls_lbl = (kv.player_class_label and trim(kv.player_class_label) ~= "") and trim(kv.player_class_label) or nil

    return {
        game_mode          = valid_game_mode,
        cup_id             = tonumber(kv.cup_id) or 0,
        cup_folder         = kv.cup_folder or "",
        cup_name           = kv.cup_name or "Championship",
        stage_index        = stage_idx,
        is_single_player   = want_sp or (kv.is_single_player == "true") or (pcount == 1),
        player_count       = pcount,
        difficulty         = tonumber(kv.difficulty) or 1,
        pickups            = (kv.pickups ~= "false"),
        laps_override      = tonumber(kv.laps_override) or 0,
        point_scheme_name  = kv.point_scheme_name or "",
        active_points      = pts,
        player_class_idx   = loaded_pcls_idx,
        player_class_label = loaded_pcls_lbl,
        cpu_class_idx      = loaded_cls_idx,
        allow_custom       = (kv.allow_custom == "true"),
        cpu_custom_skins   = (kv.cpu_custom_skins ~= "false"),
        stages             = stages,
        roster             = roster,
        stage_results      = stage_results,
    }
end

function Persistence.apply_loaded_save(saved)
    App.opt_game_mode            = GameModes.resolve(saved.game_mode, true) or GameModes.DEFAULT
    App.selected_cup_id          = saved.cup_id
    App.cup_folder               = saved.cup_folder
    App.cup_name                 = saved.cup_name
    App.stage_index              = saved.stage_index
    App.is_single_player         = (saved.is_single_player == true) or (saved.player_count == 1)
    App.player_count             = saved.player_count
    App.difficulty               = saved.difficulty
    App.opt_pickups              = saved.pickups
    App.opt_laps_override        = saved.laps_override
    App.point_scheme_name        = saved.point_scheme_name
    App.active_points            = saved.active_points
    App.opt_player_class_idx     = saved.player_class_idx or 1
    App.saved_player_class_label = saved.player_class_label
    App.opt_cpu_class_idx        = saved.cpu_class_idx
    App.opt_allow_custom     = saved.allow_custom
    App.opt_cpu_custom_skins = (saved.cpu_custom_skins ~= false)
    App.opt_cpu_count        = math.max(0, #saved.roster - saved.player_count)
    App.stages               = saved.stages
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

    SettingsBackup.restore_post_race_pause_buttons()
    SettingsBackup.set_finish_prompt_hidden(false)
    SettingsBackup.set_standings_pause(false)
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
    if not App.is_single_player then
        ml.enable_settings_multiplayer_cpu(cpu_count > 0)
    end
    ml.set_race_difficulty(App.difficulty)

    local in_race = (ml.is_in_race() == true)
    local model_list = {}
    for i = 1, native_cars do
        local entry = App.roster[i]
        model_list[i] = entry.model_id
        if entry.is_human and entry.player_id >= 1 and entry.player_id <= 4 then
            local safe_skin = sanitize_car_skin_id(entry.model_id, entry.skin_id or 0, "frontend P" .. tostring(entry.player_id))
            entry.skin_id = safe_skin
            if not in_race then
                ml.set_frontend_selected_carbox(entry.player_id, entry.model_id)
                ml.set_frontend_selected_skin(entry.player_id, safe_skin)
            end
            ml.set_player_name(entry.player_id, entry.name)
        end
    end

    local race_mode = App.get_race_game_mode()
    local loading_flag = ml.is_in_loading_screen and ml.is_in_loading_screen() or false
    log_info(string.format("Starting Stage %d/%d: %s (mode=%d, level_id=%d, laps=%d, cars=%d, native=%d, pickups=%s, loading_flag=%s)",
        App.stage_index, #App.stages, stage.name, race_mode, stage.level_id, laps, total_cars, native_cars, tostring(App.opt_pickups), tostring(loading_flag)))

    local started = ml.start_race({
        level_id          = stage.level_id,
        game_mode         = race_mode,
        difficulty        = App.difficulty,
        laps              = laps,
        cars              = native_cars,
        pickups           = (App.opt_pickups == true),
        car_model_id_list = model_list,
    })
    if started == false then
        log_info("WARNING: ml.start_race() returned false for Stage " .. tostring(App.stage_index))
    end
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
    local live_race_laps = App.get_live_race_laps()
    local newly = {}
    for _, entry in ipairs(App.roster) do
        local cid = entry.car_id
        if cid ~= nil and cid >= 0 and cid < live_car_count and App.race_finish_times[cid] == nil then
            local lap = ml.get_car_lap(cid) or 0
            if lap > live_race_laps then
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
    local live_race_laps = App.get_live_race_laps()
    local checked = 0
    for _, entry in ipairs(App.roster) do
        local cid = entry.car_id
        if cid ~= nil and cid >= 0 and cid < live_car_count then
            checked = checked + 1
            if App.race_finish_times[cid] == nil then
                local lap = ml.get_car_lap(cid) or 0
                if lap <= live_race_laps then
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
        local live_race_laps = App.get_live_race_laps()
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

            if ftime ~= nil or cur_lap > live_race_laps then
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
                local frac = (completed_laps + (vz / max_z)) / math.max(1, live_race_laps)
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

        log_info(string.format("Locked race results: finished=%d unfinished=%d laps=%d race_time=%.2f",
            #finished_list, #unfinished_list, live_race_laps, now_race_time))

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

    -- Collect all CPU car IDs (both finished and unfinished; human cars stay untouched)
    local all_cpu_cids = {}
    local min_cpu_cid = App.player_count or 1
    for _, entry in ipairs(App.roster or {}) do
        local cid = entry.car_id
        if not entry.is_human and cid ~= nil and cid >= min_cpu_cid then
            all_cpu_cids[#all_cpu_cids + 1] = cid
        end
    end

    -- Hide race HUD, restore native finish prompt & post-race pause buttons, lock hidden Pause Menu
    -- (GUI 1) to block Up/Down spectate switching & Esc, and slow all CPU cars down to a ~2.5 MPH crawl.
    ml.enable_hud(false)
    SettingsBackup.restore_post_race_pause_buttons()
    SettingsBackup.set_finish_prompt_hidden(false)
    SettingsBackup.set_standings_override(true)
    SettingsBackup.set_standings_pause(true, all_cpu_cids)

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
    UI.start_slide_in("POST_RACE_STANDINGS")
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
-- MODULE 7: PODIUM CEREMONY (STOCK 3D FINALE + CUSTOM-FRONTEND 2D CARDS + -DEV F8 PREVIEW)
-- See docs/PODIUM_SCENE.md for the complete specification.
-- ################################################################################################################################ --

local Podium = {
    rt = nil, -- Active ceremony runtime state
}

local PODIUM_MESSAGE_SECTIONS = {
    winner           = true,
    podium           = true,
    below_podium     = true,
    all_below_podium = true,
}

local function load_podium_messages()
    local pools = {
        winner           = {},
        podium           = {},
        below_podium     = {},
        all_below_podium = {},
    }
    if not ml.file_exists(PODIUM_MESSAGES_REL) then
        return pools
    end
    local text = ml.read_file(PODIUM_MESSAGES_REL)
    if not text or text == "" then
        return pools
    end
    -- Strip optional UTF-8 BOM (common on Windows editors)
    if text:sub(1, 3) == "\239\187\191" then
        text = text:sub(4)
    end
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")

    local current_section = nil
    for raw in text:gmatch("[^\n]+") do
        local line = trim(raw)
        if line ~= "" and line:sub(1, 1) ~= "#" and line:sub(1, 1) ~= ";" and line:sub(1, 2) ~= "--" then
            local sec = line:match("^%[%s*(.-)%s*%]$")
            if sec then
                local norm = trim(sec):lower():gsub("[%s%-]+", "_")
                if PODIUM_MESSAGE_SECTIONS[norm] then
                    current_section = norm
                else
                    log_info(string.format("WARNING: Unknown section [%s] in %s", sec, PODIUM_MESSAGES_REL))
                    current_section = nil
                end
            elseif current_section then
                local list = pools[current_section]
                list[#list + 1] = line
            end
        end
    end

    log_info(string.format(
        "Loaded %s (winner=%d, podium=%d, below_podium=%d, all_below_podium=%d)",
        PODIUM_MESSAGES_REL, #pools.winner, #pools.podium, #pools.below_podium, #pools.all_below_podium
    ))
    return pools
end

local function podium_pick_final_message(pools, section_key, cfg_key, locale_key)
    local override = PODIUM_CONFIG.text and PODIUM_CONFIG.text[cfg_key]
    if type(override) == "string" and override ~= "" then
        return override
    end
    local list = pools and pools[section_key]
    if list and #list > 0 then
        return list[math.random(1, #list)]
    end
    return Locale.t(locale_key)
end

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

function Podium.format_cup_finished_text(cup_name)
    local name = tostring(cup_name or "")
    local clean = name:gsub("{%x%x%x%x%x%x}", ""):lower()
    local has_cup = (clean:find("%f[%a]cup%f[%A]") ~= nil)
        or (clean:find("%f[%a]puchar%f[%A]") ~= nil)
    local locale_key = has_cup and "podium_cup_done_plain" or "podium_cup_done"
    return podium_text("cup_finished", locale_key, name)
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
    local tr = rt.trophy
    local id = tr.obj_id
    local ref_y = tr.last_y or tr.cur_y or tr.end_y

    local function is_matching_trophy(oid)
        if oid == nil or not ml.get_object_type or ml.get_object_type(oid) ~= 48 then
            return false, math.huge
        end
        if ml.get_object_pos then
            local ox, oy, oz = ml.get_object_pos(oid)
            if ox and oy and oz then
                local dx = ox - tr.x
                local dz = oz - tr.z
                if (dx * dx + dz * dz) > 900 then
                    return false, math.huge
                end
                return true, math.abs(oy - ref_y)
            end
        end
        return true, 0
    end

    local ok, cached_dy = is_matching_trophy(id)
    if ok and cached_dy <= 60 then
        return id
    end

    if ml.get_object_count and ml.get_object_type then
        local total = ml.get_object_count() or 0
        local start_idx = rt.initial_object_count or 0
        local best_oid = nil
        local best_dy = math.huge
        local best_new = false
        for oid = total - 1, 0, -1 do
            local match, dy = is_matching_trophy(oid)
            if match then
                local is_new = (oid >= start_idx)
                if (best_oid == nil)
                    or (dy + 1.0 < best_dy)
                    or (math.abs(dy - best_dy) <= 1.0 and is_new and not best_new) then
                    best_oid = oid
                    best_dy  = dy
                    best_new = is_new
                end
            end
        end
        if best_oid ~= nil then
            tr.obj_id = best_oid
            return best_oid
        end
    end

    return ok and id or nil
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
        local safe_skin = sanitize_car_skin_id(racer.model_id, racer.skin_id or 0, "podium " .. tostring(racer.name))
        racer.skin_id = safe_skin
        ml.set_car_model(cid, racer.model_id)
        ml.set_car_skin(cid, safe_skin)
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
        -- Intentionally do not register trophy in spawned_objects so it remains on the podium after the ceremony
        rt.trophy = {
            obj_id        = obj_id,
            x             = end_x,
            cur_y         = start_y,
            last_y        = start_y,
            end_y         = end_y,
            z             = end_z,
            yaw           = tyaw,
            pitch         = tpitch,
            roll          = troll,
            done          = (snap_final == true) or (obj_id == nil),
            final_snapped = false,
        }
        log_info(string.format("Spawned podium Cup object_id=%s variant=%d pos=(%.1f, %.1f->%.1f, %.1f) yaw=%.1f deg",
            tostring(obj_id), variant, end_x, start_y, end_y, end_z, math.deg(tyaw)))
    elseif snap_final then
        rt.trophy.cur_y         = end_y
        rt.trophy.done          = true
        rt.trophy.final_snapped = false
        local tid = podium_find_trophy_obj_id(rt)
        if tid then
            ml.set_object_pos(tid, end_x, end_y, end_z)
            ml.set_object_angles(tid, tyaw, tpitch, troll)
            rt.trophy.last_y        = end_y
            rt.trophy.final_snapped = true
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
        Podium.init_cards_2d(rt)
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
        Podium.init_final_msg_anim(rt)
        if (rt.msg_max_step or 1) <= 1 then
            rt.msg_step    = rt.msg_max_step or 1
            rt.phase       = "MESSAGES_HOLD"
            rt.phase_timer = 0
        end
    elseif phase == "MESSAGES_HOLD" then
        rt.msg_step = rt.msg_max_step
        rt.msg_fading_out       = false
        rt.msg_fade_out_elapsed = 0
        Podium.reveal_msg_blocks_up_to(rt, rt.msg_step)
    elseif phase == "FINAL_STANDINGS" then
        if rt.is_3d then podium_snap_cam("PODIUM") end
        App.podium_scroll_row    = 0
        App.podium_scroll_visual = 0
        UI.start_slide_in("PODIUM_STANDINGS")
    elseif phase == "FINAL_RACE_SUMMARY" then
        if rt.is_3d then podium_snap_cam("PODIUM") end
        App.podium_summary_scroll_row     = 0
        App.podium_summary_scroll_row_vis = 0
        App.podium_summary_scroll_col     = 0
        App.podium_summary_scroll_col_vis = 0
        UI.start_slide_in("PODIUM_SUMMARY")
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
    local msg_pools           = load_podium_messages()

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
            local w_msg = podium_pick_final_message(msg_pools, "winner", "winner_line", "podium_winner_line"):gsub("%%s", "")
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
            local p_msg = podium_pick_final_message(msg_pools, "podium", "podium_humans", "podium_other_med"):gsub("%%s", "")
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
            local r_msg = podium_pick_final_message(msg_pools, "below_podium", "better_luck_sub", "podium_better_sub"):gsub("%%s", "")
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
        -- 1 player only -> randomly pick from [below_podium] or [all_below_podium]
        -- 2+ players    -> [all_below_podium] / podium_better_all
        local lose_msg
        if human_count <= 1 then
            local solo_sections = {}
            if msg_pools.below_podium and #msg_pools.below_podium > 0 then
                solo_sections[#solo_sections + 1] = { "below_podium", "better_luck_sub", "podium_better_sub" }
            end
            if msg_pools.all_below_podium and #msg_pools.all_below_podium > 0 then
                solo_sections[#solo_sections + 1] = { "all_below_podium", "better_luck_all", "podium_better_all" }
            end
            if #solo_sections > 0 then
                local pick = solo_sections[math.random(1, #solo_sections)]
                lose_msg = podium_pick_final_message(msg_pools, pick[1], pick[2], pick[3])
            else
                lose_msg = podium_pick_final_message(msg_pools, "below_podium", "better_luck_sub", "podium_better_sub")
            end
        else
            lose_msg = podium_pick_final_message(msg_pools, "all_below_podium", "better_luck_all", "podium_better_all")
        end
        lose_msg = lose_msg:gsub("%%s", "")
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
    -- Immediately hide & dismiss GUI 0 before any other podium work so the native Main Menu never flashes
    SettingsBackup.hide_and_close_gui0()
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
        csv_modal       = nil, -- { mode = "EDIT"|"SAVED", ... }
        csv_exported    = nil, -- { stem, csv_path, pts_path } prevents duplicate exports in same podium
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
        if st and ped then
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

    -- Trophy smooth vertical descent (Stage 6.8) + post-descent safety snap/lock
    local tr = rt.trophy
    if tr then
        local tid = podium_find_trophy_obj_id(rt)
        if not tr.done then
            local spd = PODIUM_CONFIG.trophy.drop_speed or 110
            tr.cur_y = tr.cur_y + spd * dt
            if tr.cur_y >= tr.end_y then
                tr.cur_y = tr.end_y
                tr.done  = true
            end
            if tid then
                ml.set_object_pos(tid, tr.x, tr.cur_y, tr.z)
                ml.set_object_angles(tid, tr.yaw, tr.pitch, tr.roll)
                tr.last_y = tr.cur_y
            end
        elseif tid then
            local need_snap = not tr.final_snapped
            if not need_snap and ml.get_object_pos then
                local ox, oy, oz = ml.get_object_pos(tid)
                if ox and oy and oz then
                    if math.abs(ox - tr.x) > 0.5 or math.abs(oy - tr.end_y) > 0.5 or math.abs(oz - tr.z) > 0.5 then
                        need_snap = true
                    end
                end
            end
            if need_snap then
                ml.set_object_pos(tid, tr.x, tr.end_y, tr.z)
                ml.set_object_angles(tid, tr.yaw, tr.pitch, tr.roll)
                tr.last_y        = tr.end_y
                tr.final_snapped = true
            end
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

function Podium.init_cards_2d(rt)
    local sorted = App.podium_sorted or {}
    local steps = {}
    -- Sequential 3rd -> 2nd -> 1st reveal (auto-skips missing places when cup has < 3 racers)
    for _, pl in ipairs({ 3, 2, 1 }) do
        if sorted[pl] then
            steps[#steps + 1] = { place = pl, part = "box" }
            steps[#steps + 1] = { place = pl, part = "content" }
        end
    end

    local tm = PODIUM_CONFIG.timings or {}
    rt.cards_2d = {
        steps        = steps,
        next_idx     = 1,
        wait_timer   = 0,
        wait_target  = (#steps > 0) and (tm.cards_2d_start_delay_sec or 0.35) or 0,
        done         = (#steps == 0),
        hold_timer   = 0,
        exiting      = false,
        exit_elapsed = 0,
        winner_flash = nil,
        places       = {
            [1] = { box_shown = false, box_elapsed = 0, content_shown = false, content_elapsed = 0 },
            [2] = { box_shown = false, box_elapsed = 0, content_shown = false, content_elapsed = 0 },
            [3] = { box_shown = false, box_elapsed = 0, content_shown = false, content_elapsed = 0 },
        },
    }
end

function Podium.complete_cards_2d(rt)
    local c2d = rt and rt.cards_2d
    if not c2d then return end
    local sorted = App.podium_sorted or {}
    local winner_was_shown = c2d.places[1] and c2d.places[1].content_shown
    podium_start_fireworks()
    for _, pl in ipairs({ 3, 2, 1 }) do
        local pst = c2d.places[pl]
        if pst and sorted[pl] then
            pst.box_shown       = true
            pst.box_elapsed     = 10.0
            pst.content_shown   = true
            pst.content_elapsed = 10.0
        end
    end
    c2d.next_idx   = #c2d.steps + 1
    c2d.done       = true
    c2d.hold_timer = 0
    if not winner_was_shown and sorted[1] then
        c2d.winner_flash = 0
        ml.play_2d_sound(SFX.FANFARE, 150)
    end
end

function Podium.begin_exit_cards_2d(rt)
    local c2d = rt and rt.cards_2d
    local dur = (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.slide_duration) or 0
    if c2d and dur > 0.001 then
        c2d.exiting      = true
        c2d.exit_elapsed = 0
    else
        podium_enter_phase("FINAL_MESSAGES")
    end
end

function Podium.update_cards_2d(rt, dt)
    local c2d = rt and rt.cards_2d
    if not c2d then
        Podium.init_cards_2d(rt)
        c2d = rt.cards_2d
    end
    local tm = PODIUM_CONFIG.timings or {}

    -- Advance per-card animation timers and 1st-place golden flash timer
    for pl = 1, 3 do
        local pst = c2d.places[pl]
        if pst then
            if pst.box_shown and pst.box_elapsed < 10.0 then
                pst.box_elapsed = pst.box_elapsed + dt
            end
            if pst.content_shown and pst.content_elapsed < 10.0 then
                pst.content_elapsed = pst.content_elapsed + dt
            end
        end
    end
    if c2d.winner_flash ~= nil and c2d.winner_flash < 10.0 then
        c2d.winner_flash = c2d.winner_flash + dt
    end

    if c2d.exiting then
        c2d.exit_elapsed = (c2d.exit_elapsed or 0) + dt
        local exit_dur = (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.slide_duration) or 0.35
        if c2d.exit_elapsed >= exit_dur then
            podium_enter_phase("FINAL_MESSAGES")
        end
        return
    end

    if not c2d.done then
        c2d.wait_timer = c2d.wait_timer + dt
        while not c2d.done and c2d.wait_timer >= c2d.wait_target do
            c2d.wait_timer = c2d.wait_timer - c2d.wait_target
            local step = c2d.steps[c2d.next_idx]
            if not step then
                c2d.done       = true
                c2d.hold_timer = 0
                break
            end
            local pst = c2d.places[step.place]
            if step.part == "box" then
                pst.box_shown   = true
                pst.box_elapsed = 0
                if c2d.next_idx == 1 then
                    podium_start_fireworks()
                end
                ml.play_2d_sound(SFX.NAV, 100)
                c2d.wait_target = tm.cards_2d_content_delay_sec or 1.00
            else
                pst.content_shown   = true
                pst.content_elapsed = 0
                if step.place == 1 then
                    c2d.winner_flash = 0
                    ml.play_2d_sound(SFX.FANFARE, 150)
                else
                    ml.play_2d_sound(SFX.CONFIRM, 110, 44100)
                end
                c2d.wait_target = tm.cards_2d_next_place_sec or 1.80
            end
            c2d.next_idx = c2d.next_idx + 1
            if c2d.next_idx > #c2d.steps then
                c2d.done       = true
                c2d.hold_timer = 0
                break
            end
        end
    else
        c2d.hold_timer = c2d.hold_timer + dt
        if c2d.hold_timer >= (tm.cards_2d_hold_sec or 8.0) then
            Podium.begin_exit_cards_2d(rt)
        end
    end
end

function Podium.init_final_msg_anim(rt)
    if not rt then return end
    rt.msg_block_age        = {}
    rt.msg_fading_out       = false
    rt.msg_fade_out_elapsed = 0
    local count = math.max(1, rt.msg_max_step or #(rt.msg_blocks or {}))
    local shown = math.min(count, math.max(1, rt.msg_step or 1))
    for i = 1, shown do
        rt.msg_block_age[i] = 0
    end
end

function Podium.reveal_msg_blocks_up_to(rt, step)
    if not rt then return end
    rt.msg_block_age = rt.msg_block_age or {}
    local limit = math.max(1, step or 1)
    for i = 1, limit do
        if rt.msg_block_age[i] == nil then
            rt.msg_block_age[i] = 0
        end
    end
end

function Podium.step_final_msg_anim(rt, dt)
    if not rt or not rt.msg_block_age then return end
    for idx, age in pairs(rt.msg_block_age) do
        rt.msg_block_age[idx] = age + dt
    end
end

function Podium.begin_exit_final_messages(rt)
    if not rt or rt.msg_fading_out then return end
    local tm = PODIUM_CONFIG.timings or {}
    local fade_sec = tm.msg_fade_sec or 0.20
    if fade_sec <= 0.001 then
        podium_enter_phase("FINAL_STANDINGS")
        return
    end
    rt.msg_fading_out       = true
    rt.msg_fade_out_elapsed = 0
end

function Podium.get_msg_block_alpha(rt, idx)
    if not rt then return 1.0 end
    local tm       = PODIUM_CONFIG.timings or {}
    local fade_sec = math.max(0.001, tm.msg_fade_sec or 0.20)
    local ages     = rt.msg_block_age
    local age      = ages and ages[idx]
    local alpha_in = 1.0
    if age ~= nil then
        alpha_in = clamp(age / fade_sec, 0.0, 1.0)
    end
    local alpha_out = 1.0
    if rt.msg_fading_out then
        local stagger = math.max(0.0, tm.msg_fade_out_stagger_sec or 0.08)
        local start_t = (math.max(1, idx or 1) - 1) * stagger
        local t_out   = ((rt.msg_fade_out_elapsed or 0) - start_t) / fade_sec
        alpha_out     = 1.0 - clamp(t_out, 0.0, 1.0)
    end
    return alpha_in * alpha_out
end

function Podium.update(dt)
    local step_dt = math.min(dt or 0.016, 0.1)
    if ml.get_gui() == 0 then
        SettingsBackup.hide_and_close_gui0()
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

    -- Apply camera every frame (letting INIT_POSE settle native menu camera first)
    if rt.is_3d and rt.phase ~= "INIT_POSE" and App.podium_cam then
        local c = App.podium_cam
        ml.set_camera_pos(c.x, c.y, c.z)
        ml.set_camera_angles(c.yaw, c.pitch, c.roll)
    end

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
        Podium.update_cards_2d(rt, step_dt)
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
        Podium.step_final_msg_anim(rt, step_dt)
        rt.phase_timer = rt.phase_timer + step_dt
        if rt.phase_timer >= (tm.msg_step_sec or 2.0) then
            rt.phase_timer = 0
            rt.msg_step = rt.msg_step + 1
            Podium.reveal_msg_blocks_up_to(rt, rt.msg_step)
            ml.play_2d_sound(SFX.NAV, 90)
            if rt.msg_step >= rt.msg_max_step then
                podium_enter_phase("MESSAGES_HOLD")
            end
        end
    elseif p == "MESSAGES_HOLD" then
        Podium.step_final_msg_anim(rt, step_dt)
        if rt.msg_fading_out then
            rt.msg_fade_out_elapsed = (rt.msg_fade_out_elapsed or 0) + step_dt
            local fade_sec  = math.max(0.001, tm.msg_fade_sec or 0.20)
            local stagger   = math.max(0.0, tm.msg_fade_out_stagger_sec or 0.08)
            local count     = math.max(1, rt.msg_max_step or #(rt.msg_blocks or {}))
            local total_dur = fade_sec + math.max(0, count - 1) * stagger
            if rt.msg_fade_out_elapsed >= total_dur then
                podium_enter_phase("FINAL_STANDINGS")
            end
        else
            rt.phase_timer = rt.phase_timer + step_dt
            if rt.phase_timer >= (tm.msg_hold_sec or 15.0) then
                Podium.begin_exit_final_messages(rt)
            end
        end
    elseif p == "EXIT_CAM_GLIDE" then
        if not rt.cam_anim or rt.cam_anim.done then
            Podium.exit_to_main_menu()
        end
    end
end

local function podium_begin_exit_to_menu()
    local rt = Podium.rt
    local exit_screen = nil
    if rt and rt.phase == "FINAL_RACE_SUMMARY" then
        exit_screen = "PODIUM_SUMMARY"
    elseif rt and rt.phase == "FINAL_STANDINGS" then
        exit_screen = "PODIUM_STANDINGS"
    end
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
        if exit_screen then
            UI.start_slide_out(exit_screen)
        end
    elseif exit_screen and (MENU_ANIM_CONFIG.slide_duration or 0) > 0.001 then
        rt.phase       = "EXIT_SUMMARY_OUT"
        rt.phase_timer = 0
        rt.exit_screen = exit_screen
        UI.start_slide_out(exit_screen, function()
            Podium.exit_to_main_menu()
        end)
    else
        Podium.exit_to_main_menu()
    end
end

-- Two-step smart skip (ENTER / FIRE)
function Podium.handle_accept()
    local rt = Podium.rt
    if not rt then return end
    if (rt.phase == "FINAL_STANDINGS" and UI.is_anim_blocking("PODIUM_STANDINGS"))
        or (rt.phase == "FINAL_RACE_SUMMARY" and UI.is_anim_blocking("PODIUM_SUMMARY")) then
        return
    end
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
        -- Two-step smart skip: 1st press reveals all remaining cards into final hold; 2nd press slides cards down to FINAL_MESSAGES
        if rt.cards_2d and not rt.cards_2d.done then
            Podium.complete_cards_2d(rt)
        elseif rt.cards_2d and not rt.cards_2d.exiting then
            Podium.begin_exit_cards_2d(rt)
        else
            podium_enter_phase("FINAL_MESSAGES")
        end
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
        if not rt.msg_fading_out then
            Podium.begin_exit_final_messages(rt)
        else
            podium_enter_phase("FINAL_STANDINGS")
        end
    elseif p == "FINAL_STANDINGS" then
        UI.start_slide_out("PODIUM_STANDINGS", function()
            podium_enter_phase("FINAL_RACE_SUMMARY")
        end)
    elseif p == "FINAL_RACE_SUMMARY" then
        podium_begin_exit_to_menu()
    elseif p == "EXIT_CAM_GLIDE" or p == "EXIT_SUMMARY_OUT" then
        Podium.exit_to_main_menu()
    end
end

-- Esc / PAUSE during Stages 1-10: jump straight to Stage 11 (Final Standings) with full 3D podium finalized;
-- on Stage 11 or Stage 12: exit straight to Main Menu
function Podium.jump_to_final_standings()
    local rt = Podium.rt
    if not rt then return end
    if (rt.phase == "FINAL_STANDINGS" and UI.is_anim_blocking("PODIUM_STANDINGS"))
        or (rt.phase == "FINAL_RACE_SUMMARY" and UI.is_anim_blocking("PODIUM_SUMMARY")) then
        return
    end
    if ml.time_now() < App.input_unlock_time then return end
    App.input_unlock_time = ml.time_now() + (PODIUM_CONFIG.timings.skip_debounce_sec or 0.28)
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)

    if rt.phase == "FINAL_STANDINGS" or rt.phase == "FINAL_RACE_SUMMARY" then
        podium_begin_exit_to_menu()
        return
    elseif rt.phase == "EXIT_CAM_GLIDE" or rt.phase == "EXIT_SUMMARY_OUT" then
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
    UI.reset_anim()
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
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
    if SettingsBackup.gui0_normal_pos and ml.set_gui_pos and (ml.get_gui and ml.get_gui() == 0) then
        ml.set_gui_pos(SettingsBackup.gui0_normal_pos.x, SettingsBackup.gui0_normal_pos.y)
    end
end

-- Cup Results CSV + Companion _Details.txt Exporter (Stage 11 & Stage 12)
Podium.CUP_RESULTS_SUBDIR = DATA_DIR .. "/cup_results"
Podium.CUP_RESULTS_REL    = "mods/" .. DATA_DIR .. "/cup_results"

function Podium.sanitize_csv_stem(raw)
    local s = trim(tostring(raw or ""))
    -- Strip accidental extension suffix if user typed .csv or _Details.txt
    s = s:gsub("%.[Cc][Ss][Vv]$", "")
    s = s:gsub("_[Dd][Ee][Tt][Aa][Ii][Ll][Ss]%.[Tt][Xx][Tt]$", "")
    s = s:gsub("_[Pp][Oo][Ii][Nn][Tt][Ss]%.[Tt][Xx][Tt]$", "")
    s = s:gsub("%s+", "_")
    s = s:gsub("[^A-Za-z0-9_%-]", "")
    s = s:gsub("_+", "_")
    s = s:gsub("^[%_%-]+", ""):gsub("[%_%-]+$", "")
    if #s > 64 then
        s = s:sub(1, 64):gsub("[%_%-]+$", "")
    end
    return s
end

function Podium.build_default_csv_stem()
    local cup_slug = Podium.sanitize_csv_stem(App.cup_name or App.cup_folder or "Cup")
    if cup_slug == "" then cup_slug = "Cup" end

    -- Future-proof: use os.date if a newer Modloader version ever exposes Lua's os library
    if type(os) == "table" and type(os.date) == "function" then
        local ok_dt, dt_str = pcall(os.date, "%Y-%m-%d_%H-%M-%S")
        if ok_dt and type(dt_str) == "string" and dt_str ~= "" then
            local base = Podium.sanitize_csv_stem(dt_str .. "_" .. cup_slug)
            local candidate = base
            local suf = 2
            while ml.file_exists(Podium.CUP_RESULTS_REL .. "/" .. candidate .. ".csv")
                or ml.file_exists(Podium.CUP_RESULTS_REL .. "/" .. candidate .. "_Details.txt") do
                candidate = base .. "_" .. tostring(suf)
                suf = suf + 1
            end
            return candidate
        end
    end

    -- Fallback for sandboxed Modloader without os.date: auto-incrementing 3-digit prefix
    local max_num = 0
    local entries = ml.list_files and ml.list_files(Podium.CUP_RESULTS_REL) or nil
    if type(entries) == "table" then
        for _, fname in ipairs(entries) do
            if type(fname) == "string" then
                local num_str = fname:match("^(%d+)_")
                if num_str then
                    local n = tonumber(num_str)
                    if n and n > max_num then max_num = n end
                end
            end
        end
    end

    local next_num = max_num + 1
    local candidate = Podium.sanitize_csv_stem(string.format("%03d_%s", next_num, cup_slug))
    while ml.file_exists(Podium.CUP_RESULTS_REL .. "/" .. candidate .. ".csv")
        or ml.file_exists(Podium.CUP_RESULTS_REL .. "/" .. candidate .. "_Details.txt") do
        next_num = next_num + 1
        candidate = Podium.sanitize_csv_stem(string.format("%03d_%s", next_num, cup_slug))
    end
    return candidate
end

function Podium.csv_escape(val)
    local s = tostring(val or ""):gsub("{%x%x%x%x%x%x}", "")
    if s:find('[;"\r\n]') then
        s = '"' .. s:gsub('"', '""') .. '"'
    end
    return s
end

function Podium.format_stage_csv_header(st, stage_idx)
    local name = (st and st.name and st.name ~= "") and st.name
        or ((st and st.folder and st.folder ~= "") and st.folder or ("Track " .. tostring(stage_idx)))
    name = name:gsub("{%x%x%x%x%x%x}", "")
    if st and st.mirrored and st.reversed then
        return name .. " [MR]"
    elseif st and st.mirrored then
        return name .. " [M]"
    elseif st and st.reversed then
        return name .. " [R]"
    end
    return name
end

function Podium.format_csv_racer_name(entry)
    if not entry then return "" end
    local clean_name = tostring(entry.name or ""):gsub("{%x%x%x%x%x%x}", "")
    if entry.is_human then
        local car_name = nil
        if entry.model_id ~= nil then
            car_name = CarCatalogCache.get_car_name(entry.model_id)
        end
        if car_name and car_name ~= "" then
            car_name = tostring(car_name):gsub("{%x%x%x%x%x%x}", "")
            return string.format("%s (%s)", clean_name, car_name)
        end
    end
    return clean_name
end

function Podium.get_race_difficulty_label(diff_id)
    local d = tonumber(diff_id)
    if d == 0 then return "Simulation"
    elseif d == 1 then return "Arcade"
    elseif d == 2 then return "Console"
    elseif d == 3 then return "Junior RC"
    end
    return tostring(diff_id or "Unknown")
end

function Podium.get_cpu_class_english_label(idx)
    local custom = CustomCpuClasses.get_by_idx(idx)
    if custom then
        return tostring(custom.name or "Custom"):gsub("{%x%x%x%x%x%x}", "")
    end
    local names = {
        [1]  = "Cup Classes",
        [2]  = "Match Players Cars",
        [3]  = "Match Players Class",
        [4]  = "Any Rating (Wildcard)",
        [5]  = "Rookie",
        [6]  = "Amateur",
        [7]  = "Advanced",
        [8]  = "Semi-Pro",
        [9]  = "Pro",
        [10] = "Super Pro",
        [11] = "Clockwork Carnage",
    }
    return names[idx] or names[1]
end

function Podium.export_cup_results_csv(raw_stem)
    local stem = Podium.sanitize_csv_stem(raw_stem)
    if stem == "" then
        return false, Locale.t("csv_export_empty_err")
    end

    local sorted     = App.podium_sorted or {}
    local stages     = App.stages or {}
    local results_2d = App.stage_results or {}

    -- Build semicolon-delimited CSV (Header: Racer;Track 1;...;Total)
    local csv_lines = {}
    local hdr = { Podium.csv_escape("Racer") }
    for s = 1, #stages do
        hdr[#hdr + 1] = Podium.csv_escape(Podium.format_stage_csv_header(stages[s], s))
    end
    hdr[#hdr + 1] = Podium.csv_escape("Total")
    csv_lines[#csv_lines + 1] = table.concat(hdr, ";")

    for _, entry in ipairs(sorted) do
        local row = { Podium.csv_escape(Podium.format_csv_racer_name(entry)) }
        for s = 1, #stages do
            local st_map = results_2d[s]
            local rec    = st_map and st_map[entry.slot] or nil
            if not rec or rec.skipped or not rec.place then
                row[#row + 1] = "0"
            else
                row[#row + 1] = tostring(tonumber(rec.points) or 0)
            end
        end
        row[#row + 1] = tostring(tonumber(entry.points) or 0)
        csv_lines[#csv_lines + 1] = table.concat(row, ";")
    end

    -- Build companion _Details.txt (extended metadata with Points line first + Cup Configuration)
    local pts = (App.active_points and #App.active_points > 0) and App.active_points or { 10, 6, 4, 3, 2, 1 }
    local pts_str = {}
    for i = 1, #pts do
        pts_str[i] = tostring(tonumber(pts[i]) or 0)
    end
    local scheme_name = (App.point_scheme_name and App.point_scheme_name ~= "") and App.point_scheme_name or "Cup Default"
    local clean_scheme = tostring(scheme_name):gsub("{%x%x%x%x%x%x}", "")
    local pcount = math.max(1, tonumber(App.player_count) or 1)
    local mode_str = (App.is_single_player or pcount <= 1)
        and "Single Player"
        or string.format("Split-Screen (%d Players)", pcount)
    local cup_label = tostring(App.cup_name or App.cup_folder or "Cup"):gsub("{%x%x%x%x%x%x}", "")

    local total_cars = (#sorted > 0) and #sorted or (pcount + (tonumber(App.opt_cpu_count) or 0))
    local cpu_count  = math.max(0, total_cars - pcount)
    local laps_ov    = tonumber(App.opt_laps_override) or 0
    local laps_str   = (laps_ov > 0) and string.format("Forced %d", laps_ov) or "Cup Default (Per Stage)"
    local pickups_str = (App.opt_pickups ~= false) and "ON" or "OFF"
    local pcls_str   = (App.saved_player_class_label and App.saved_player_class_label ~= "")
        and App.saved_player_class_label
        or CustomCpuClasses.get_player_english_label(App.opt_player_class_idx or 1)
    local cls_idx    = App.opt_cpu_class_idx or 1
    local _, _, pool_forced = CustomCpuClasses.resolve_effective_cpu_class(cls_idx, App.opt_player_class_idx or 1)
    local pool_str   = pool_forced and "Stock + Custom (Forced)"
        or ((App.opt_allow_custom == true) and "Stock + Custom" or "Stock Only")
    local skins_str  = (App.opt_cpu_custom_skins ~= false) and "Use Custom Skins" or "Stock Only"

    local txt_lines = {
        "Points: " .. table.concat(pts_str, ", "),
        "Cup: " .. cup_label,
        "Game Mode: " .. tostring(GameModes.resolve(App.opt_game_mode, true) or GameModes.DEFAULT),
        "Point System: " .. clean_scheme,
        "Mode: " .. mode_str,
        "Difficulty: " .. Podium.get_race_difficulty_label(App.difficulty),
        "",
        "Cup Configuration:",
        "Tracks: " .. tostring(#stages),
        string.format("Number of cars: %d (%d CPU)", total_cars, cpu_count),
        "Laps: " .. laps_str,
        "Point System: " .. clean_scheme,
        "Pickups: " .. pickups_str,
        "Player Car Class: " .. pcls_str,
        "CPU Car Class: " .. Podium.get_cpu_class_english_label(cls_idx),
        "CPU Car Pool: " .. pool_str,
        "CPU Custom Skins: " .. skins_str,
    }

    ml.create_dir(DATA_DIR)
    ml.create_dir(Podium.CUP_RESULTS_SUBDIR)

    local csv_rel_under_mods = Podium.CUP_RESULTS_SUBDIR .. "/" .. stem .. ".csv"
    local pts_rel_under_mods = Podium.CUP_RESULTS_SUBDIR .. "/" .. stem .. "_Details.txt"

    local ok_csv = ml.write_file(csv_rel_under_mods, table.concat(csv_lines, "\n") .. "\n", false)
    local ok_pts = ok_csv and ml.write_file(pts_rel_under_mods, table.concat(txt_lines, "\n") .. "\n", false)
    if not (ok_csv and ok_pts) then
        return false, Locale.t("csv_export_write_err")
    end

    local res = {
        stem     = stem,
        dir_path = Podium.CUP_RESULTS_REL .. "/",
        csv_name = stem .. ".csv",
        pts_name = stem .. "_Details.txt",
        csv_path = "mods/" .. csv_rel_under_mods,
        pts_path = "mods/" .. pts_rel_under_mods,
    }
    if Podium.rt then
        Podium.rt.csv_exported = res
    end
    log_info(string.format("Exported cup results CSV -> %s (+ %s)", res.csv_path, res.pts_path))
    return true, res
end

function Podium.sdl_key_to_csv_char(key)
    if type(key) ~= "number" or key < 32 or key > 126 then
        return nil
    end
    local shift = ml.is_key_down and (ml.is_key_down(KEY.LSHIFT) or ml.is_key_down(KEY.RSHIFT)) or false
    if key == 32 then
        return "_"
    elseif key >= 97 and key <= 122 then
        return shift and string.char(key - 32) or string.char(key)
    elseif key >= 48 and key <= 57 then
        if not shift then return string.char(key) end
        return nil
    elseif key == 45 then
        return shift and "_" or "-"
    elseif key == 95 then
        return "_"
    end
    return nil
end

function Podium.open_csv_export()
    local rt = Podium.rt
    if not rt then return end
    if rt.phase ~= "FINAL_STANDINGS" and rt.phase ~= "FINAL_RACE_SUMMARY" then return end
    if (rt.phase == "FINAL_STANDINGS" and UI.is_anim_blocking("PODIUM_STANDINGS"))
        or (rt.phase == "FINAL_RACE_SUMMARY" and UI.is_anim_blocking("PODIUM_SUMMARY")) then
        return
    end

    if rt.csv_exported then
        rt.csv_modal = {
            mode     = "SAVED",
            already  = true,
            dir_path = rt.csv_exported.dir_path,
            csv_name = rt.csv_exported.csv_name,
            pts_name = rt.csv_exported.pts_name,
            csv_path = rt.csv_exported.csv_path,
            pts_path = rt.csv_exported.pts_path,
            timer    = 5.0,
        }
        App.input_unlock_time = ml.time_now() + 0.18
        ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        return
    end

    rt.csv_modal = {
        mode      = "EDIT",
        file_name = Podium.build_default_csv_stem(),
        error_msg = nil,
    }
    App.input_unlock_time = ml.time_now() + 0.18
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
end

function Podium.handle_csv_modal_key(key, action)
    local rt = Podium.rt
    local modal = rt and rt.csv_modal or nil
    if not modal then return false end

    if modal.mode == "SAVED" then
        if ml.time_now() >= (App.input_unlock_time or 0) and (is_accept_input(key, action) or is_back_input(key, action)) then
            rt.csv_modal = nil
            App.input_unlock_time = ml.time_now() + 0.20
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        end
        return true
    end

    -- mode == "EDIT" (use raw keys so WASD typing is never hijacked by car action bindings)
    local raw_back   = (key == KEY.ESCAPE or key == PAD.B or key == PAD.BACK or key == PAD.START)
    local raw_accept = (key == KEY.RETURN or key == KEY.KP_ENTER or key == PAD.A)

    if raw_back then
        rt.csv_modal = nil
        App.input_unlock_time = ml.time_now() + 0.20
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        return true
    end

    if key == KEY.BACKSPACE or key == KEY.DELETE then
        local cur = modal.file_name or ""
        if #cur > 0 then
            modal.file_name = cur:sub(1, #cur - 1)
            modal.error_msg = nil
            ml.play_2d_sound(SFX.NAV, 70)
        end
        return true
    end

    if raw_accept then
        local ok, res_or_err = Podium.export_cup_results_csv(modal.file_name)
        if ok then
            rt.csv_modal = {
                mode     = "SAVED",
                already  = false,
                dir_path = res_or_err.dir_path,
                csv_name = res_or_err.csv_name,
                pts_name = res_or_err.pts_name,
                csv_path = res_or_err.csv_path,
                pts_path = res_or_err.pts_path,
                timer    = 5.0,
            }
            App.input_unlock_time = ml.time_now() + 0.22
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        else
            modal.error_msg = res_or_err
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        end
        return true
    end

    local ch = Podium.sdl_key_to_csv_char(key)
    if ch then
        local cur = modal.file_name or ""
        if #cur < 64 then
            modal.file_name = cur .. ch
            modal.error_msg = nil
            ml.play_2d_sound(SFX.NAV, 60)
        end
    end
    return true
end

-- -dev Mock Podium Preview (F8 = Human Winner, LShift+F8 = CPU Winner; active ONLY in -dev mode)
function Podium.start_mock_podium(cpu_wins)
    local total_models = math.max(1, ml.get_total_car_models_count() or 8)
    local function safe_mid(m) return m % total_models end

    App.cup_name             = "Platinum"
    App.cup_folder           = "platinum"
    App.is_single_player     = false
    App.difficulty           = 1
    App.active_points        = { 10, 6, 4, 3, 2, 1 }
    App.point_scheme_name    = "Classic Re-Volt"
    App.opt_cpu_count        = cpu_wins and 6 or 5
    App.opt_laps_override    = 0
    App.opt_pickups              = true
    App.opt_player_class_idx     = 1
    App.saved_player_class_label = nil
    App.opt_cpu_class_idx        = 1
    App.opt_allow_custom     = true
    App.opt_cpu_custom_skins = true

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

function MenuFlow.find_gui2_donor_button(label)
    if App.gui2_donor ~= nil then return App.gui2_donor end
    local want_len = math.max(20, #(label or "Custom Championship") + 1)
    local forbidden = {}
    local cur_cnt = (ml.get_current_gui_buttons_count and ml.get_current_gui_buttons_count()) or 0
    for idx = 0, math.max(cur_cnt - 1, 7) do
        local sid = (idx < cur_cnt and ml.get_current_gui_button_string_id and ml.get_current_gui_button_string_id(idx))
            or get_gui_button_str_id(2, idx)
        if sid ~= nil then
            forbidden[sid] = true
        end
    end
    -- Keep GUI 0 btn 0 (+ adjacent slot) untouched for full coexistence with cargame_mode.lua
    local cg_sid = get_gui_button_str_id(0, 0)
    if cg_sid ~= nil then
        forbidden[cg_sid]     = true
        forbidden[cg_sid + 1] = true
    end

    local candidates = {
        { 10, 0 }, { 10, 1 }, { 10, 2 }, { 10, 3 }, { 10, 4 },
        { 18, 0 }, { 18, 1 }, { 18, 2 },
        { 0, 2 },  { 0, 3 },  { 0, 1 },
    }

    local chosen = nil
    for _, cand in ipairs(candidates) do
        local sid = get_gui_button_str_id(cand[1], cand[2])
        if sid ~= nil and not forbidden[sid] then
            local s1 = ml.read_string(sid, 1)
            if s1 and #s1 >= want_len then
                chosen = { gui = cand[1], btn = cand[2], sid = sid, slots = 1 }
                break
            elseif not forbidden[sid + 1] then
                local s2 = ml.read_string(sid, 2)
                if s2 and #s2 >= want_len then
                    chosen = { gui = cand[1], btn = cand[2], sid = sid, slots = 2 }
                    break
                elseif not forbidden[sid + 2] then
                    local s3 = ml.read_string(sid, 3)
                    if s3 and #s3 >= want_len then
                        chosen = { gui = cand[1], btn = cand[2], sid = sid, slots = 3 }
                        break
                    end
                end
            end
        end
    end

    if not chosen then
        local sid10 = get_gui_button_str_id(10, 0)
        local sid02 = get_gui_button_str_id(0, 2)
        if sid10 ~= nil then
            chosen = { gui = 10, btn = 0, sid = sid10, slots = 2 }
        elseif sid02 ~= nil then
            chosen = { gui = 0, btn = 2, sid = sid02, slots = 2 }
        end
    end

    if chosen then
        App.gui2_donor = chosen
        log_info(string.format("Selected GUI 2 donor button {%d, %d} (string_id=%d, slots=%d) for Custom Championship",
            chosen.gui, chosen.btn, chosen.sid, chosen.slots))
    else
        log_info("WARNING: Could not find a donor button for GUI 2 Custom Championship injection")
    end
    return App.gui2_donor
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

-- Native RVGL GUI pulsed briefly on entering unified SELECT_CUP so RVGL smoothly moves
-- the frontend camera to the Cup/Custom-Cup view (works on stock levels/frontend and custom frontends):
--   17  = Championship Selection Screen with a custom cup selected (>= 4, same camera as GUI 17 + Left)
--         Automatically falls back to GUI 7 (Cup Summary) if no custom cups are installed in cups/.
--   7   = Track/Championship Confirm Screen (Cup Summary)
--   nil = Disable camera movement
MenuFlow.CUP_SELECT_CAM_GUI_ID = 17

function MenuFlow.cancel_pending_transition()
    App.transition_seq = (App.transition_seq or 0) + 1
    if App.transition_timer_id ~= nil and ml.clear_timeout then
        ml.clear_timeout(App.transition_timer_id)
    end
    App.transition_timer_id    = nil
    App.transition_started_at  = nil
    App.transition_target      = nil
    App.transition_fallback_fn = nil
    UI.reset_anim()
end

function MenuFlow.cancel_prevmenu_repair()
    if App.prevmenu_repair_timer_id ~= nil and ml.clear_timeout then
        ml.clear_timeout(App.prevmenu_repair_timer_id)
    end
    App.prevmenu_repair_timer_id = nil
end

function MenuFlow.reset_setup_nav_state(reset_prestart)
    App.setup_player_idx           = 1
    App.cars_advancing_next_player = false
    App.gui5_opened_from_lua       = false
    App.gui4_opened_from_lua       = false
    App.expecting_native_gui       = nil
    App.expecting_native_since     = nil
    App.expecting_recovery_sent    = false
    App.car_search_active_until    = nil
    App.difficulty_confirmed       = false
    App.native_gui_seen_open       = false
    App.native_gui_missing_since   = nil
    App.gui5_entered_at            = nil
    App.gui5_locks_applied         = false
    if reset_prestart then
        App.prestart_initialized = false
    end
end

-- Returns true only when GUI 20 was entered via local Split-Screen (GUI 19), never Online Multiplayer (GUI 18).
function MenuFlow.is_gui20_splitscreen()
    local gmode = ml.get_game_mode and ml.get_game_mode() or 10
    if gmode == 4 or gmode == 6 then
        return false
    end
    if App.gui20_is_splitscreen ~= nil then
        return App.gui20_is_splitscreen == true
    end
    -- Fallback only when hot-reloaded (-dev Ctrl+M) directly while GUI 20 is already open
    if gmode == 15 or gmode == 16 then
        return true
    end
    return (ml.get_racing_player_count and (ml.get_racing_player_count() or 1) or 1) >= 2
end

function MenuFlow.is_frontend_setup_state()
    local s = App.state
    if s == "SELECT_CUP"
        or s == "PRE_START_SETTINGS"
        or s == "TRANSITIONING"
        or s == "SELECT_DIFFICULTY"
        or s == "SELECT_NAMES"
        or s == "SELECT_CARS"
        or s == "RESUME_PROMPT"
        or s == "STAGE_TRANSITION_FADE"
        or s == "PODIUM_CEREMONY" then
        return true
    end
    -- Custom frontends with identical camera points (e.g. frontendh1/h2/h4) can leave RVGL's
    -- is_in_loading_screen() flag stuck true after menu transitions even while a native GUI is open.
    if s == "IDLE" and (not ml.is_in_race()) and (ml.get_gui() or -1) >= 0 then
        return true
    end
    return false
end

function MenuFlow.restore_cup_cam_saved_champ()
    if App.cup_cam_saved_champ ~= nil and ml.set_frontend_selected_championship then
        ml.set_frontend_selected_championship(App.cup_cam_saved_champ)
    end
    App.cup_cam_saved_champ = nil
end

function MenuFlow.stop_cup_summary_camera_pulse()
    App.cup_cam_pulse_active     = false
    App.cup_cam_pulse_gui        = nil
    App.cup_cam_pulse_target_cid = nil
    App.cup_cam_pulse_started_at = 0
    App.cup_cam_pulse_hold       = 0
    if SettingsBackup.cup_cam_override then
        ml.close_gui()
        App.last_close_gui_time = ml.time_now() or 0
        SettingsBackup.set_cup_cam_override(false)
    end
    if App.cup_cam_saved_color ~= nil and ml.set_gui_color then
        ml.set_gui_color(App.cup_cam_saved_color)
    end
    App.cup_cam_saved_color = nil
    SettingsBackup.set_nav_sfx_muted(false)
    ml.set_game_mode(App.get_race_game_mode())
end

function MenuFlow.start_cup_summary_camera_pulse()
    local cam_gui = MenuFlow.CUP_SELECT_CAM_GUI_ID
    if not cam_gui then
        ml.close_gui()
        App.last_close_gui_time = ml.time_now() or 0
        ml.set_game_mode(App.get_race_game_mode())
        return
    end

    -- Snapshot current frame color so pulsing a native GUI never randomly changes the UI theme color
    if App.cup_cam_saved_color == nil and ml.get_gui_color then
        App.cup_cam_saved_color = ml.get_gui_color()
    end

    local target_cid = nil
    if cam_gui == 17 then
        local total_cups = (ml.get_total_championships_count and ml.get_total_championships_count()) or 0
        if total_cups > 4 and ml.set_frontend_selected_championship then
            -- Select the last custom cup (same cup as pressing Left from Bronze on GUI 17 -> TROPHYUSER camera)
            if App.cup_cam_saved_champ == nil and ml.get_frontend_selected_championship then
                App.cup_cam_saved_champ = ml.get_frontend_selected_championship()
            end
            target_cid = total_cups - 1
            ml.set_frontend_selected_championship(target_cid)
        else
            -- Vanilla-only install (no custom cups in cups/): fall back cleanly to GUI 7 Cup Summary camera
            cam_gui = 7
        end
    end

    SettingsBackup.set_nav_sfx_muted(true)
    SettingsBackup.set_cup_cam_override(true)
    SettingsBackup.set_gui20_override(false)
    SettingsBackup.set_gui2_override(false)
    ml.set_game_mode(7)
    ml.open_gui(cam_gui)
    if App.cup_cam_saved_color ~= nil and ml.set_gui_color then
        ml.set_gui_color(App.cup_cam_saved_color)
    end
    App.cup_cam_pulse_active     = true
    App.cup_cam_pulse_gui        = cam_gui
    App.cup_cam_pulse_target_cid = target_cid
    App.cup_cam_pulse_started_at = ml.time_now() or 0
    -- For GUI 17 custom-cup camera, hold 1 tick after GUI 17 opens so re-asserted target_cid is applied by RVGL
    App.cup_cam_pulse_hold       = (target_cid ~= nil) and 1 or 0
end

local function schedule_menu_transition(delay_ms, fn, target_state)
    MenuFlow.cancel_pending_transition()
    MenuFlow.cancel_prevmenu_repair()
    local my_seq = App.transition_seq
    App.state                  = "TRANSITIONING"
    App.menu_stack_dirty       = true
    App.transition_started_at  = ml.time_now()
    App.transition_target      = target_state
    App.transition_fallback_fn = fn
    App.transition_timer_id = ml.set_timeout(delay_ms or 50, function()
        if App.state == "TRANSITIONING" and App.transition_seq == my_seq then
            App.transition_timer_id    = nil
            App.transition_started_at  = nil
            App.transition_target      = nil
            App.transition_fallback_fn = nil
            fn()
        end
    end)
end

function MenuFlow.play_boxslide_sfx()
    if ml.play_2d_sound_custom then
        local path = SFX.BOXSLIDE_PATH
        if not ml.file_exists or ml.file_exists(path) then
            local sfx_vol = (ml.get_sfx_volume and ml.get_sfx_volume()) or 100
            if sfx_vol <= 0 then return end
            local vol = clamp((sfx_vol / 100.0) * (SFX.BOXSLIDE_GAIN or 0.70), 0.0, 1.0)
            if ml.play_2d_sound_custom(path, vol, 1.0, 0.0) then
                return
            end
        end
    end
    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
end

function MenuFlow.rebuild_filtered_cups(preferred_key)
    local prev_cup = (App.cup_filtered_list and App.cup_filtered_list[App.cup_sel_idx]) or nil
    local want_key = preferred_key or (prev_cup and prev_cup.cup_key) or App.cup_last_key

    local filtered = CupParser.filter_unified_cups(
        App.cup_all_list, App.cup_source_filter or "all", App.cup_search_text or ""
    )
    App.cup_filtered_list = filtered

    if #filtered == 0 then
        App.cup_sel_idx      = 1
        App.cup_track_scroll = 0
        return 0
    end

    local matched_idx = nil
    if want_key then
        for i = 1, #filtered do
            if filtered[i].cup_key == want_key then
                matched_idx = i
                break
            end
        end
    end

    if matched_idx then
        App.cup_sel_idx = matched_idx
    else
        App.cup_sel_idx      = 1
        App.cup_track_scroll = 0
    end
    local cur = filtered[App.cup_sel_idx]
    if cur then
        App.cup_last_key = cur.cup_key
    end
    return #filtered
end

function MenuFlow.rebuild_edit_map_filtered(ed, preferred_level_id)
    if not ed then return 0 end
    local prev_entry = (ed.catalog and ed.catalog[ed.cat_idx]) or nil
    local want_lid   = preferred_level_id or (prev_entry and prev_entry.level_id) or ed.last_level_id

    local filtered = CupParser.filter_selectable_tracks(ed.all_catalog, ed.search_text or "")
    ed.catalog = filtered

    if #filtered == 0 then
        ed.cat_idx = 1
        return 0
    end

    local matched_idx = nil
    if want_lid ~= nil then
        for i = 1, #filtered do
            if filtered[i].level_id == want_lid then
                matched_idx = i
                break
            end
        end
    end

    ed.cat_idx = matched_idx or 1
    local cur = filtered[ed.cat_idx]
    if cur then
        ed.last_level_id = cur.level_id
        if not CupParser.can_level_reverse(cur) then
            ed.reversed = false
        end
    end
    return #filtered
end

function MenuFlow.enter_cup_selection(preserve_filter, immediate_cam)
    -- Idempotent guard: ignore duplicate re-entry while already inside or transitioning to SELECT_CUP
    if App.state == "SELECT_CUP" or (App.state == "TRANSITIONING" and App.transition_target == "SELECT_CUP") then
        return
    end

    -- Lock state immediately before disk scan so rapid key taps or stale timers cannot race
    MenuFlow.cancel_pending_transition()
    MenuFlow.cancel_prevmenu_repair()
    MenuFlow.reset_setup_nav_state(true)
    App.state             = "TRANSITIONING"
    App.transition_target = "SELECT_CUP"

    -- When entering from GUI 20 under gui20_override, kick off the GUI 7 camera pulse immediately
    -- (before the cup scan / 1-tick transition) so RVGL begins fading GUI 20 -> Cup Summary with minimal delay.
    local cam_started = false
    if immediate_cam then
        MenuFlow.start_cup_summary_camera_pulse()
        cam_started = true
    end

    SettingsBackup.capture_game_settings()
    App.random_cars_setup_active = (SettingsBackup.saved_settings ~= nil and SettingsBackup.saved_settings.random_cars == true)
    ml.enable_random_cars(false)
    ml.enable_random_tracks(false)
    SettingsBackup.restore_temp_player_car_locks()
    SettingsBackup.restore_cup_unlocks()
    SettingsBackup.set_track_sfx_muted(false)

    local all_cups, cnt_orig, cnt_mod_custom = CupParser.build_unified_cup_list()
    App.cup_all_list           = all_cups
    App.cup_count_game         = cnt_orig
    App.cup_count_mod          = cnt_mod_custom
    App.mod_cups_count         = cnt_mod_custom
    App.cup_parse_error_modal  = nil
    App.cup_delete_modal       = nil
    App.cup_missing_cars_modal = nil
    if not preserve_filter then
        App.cup_source_filter = "all"
        App.cup_search_text   = ""
    end
    MenuFlow.rebuild_filtered_cups(App.cup_last_key)
    App.cup_track_scroll = 0

    schedule_menu_transition(15, function()
        App.state             = "SELECT_CUP"
        App.input_unlock_time = ml.time_now() + 0.16
        UI.start_slide_in("SELECT_CUP")
        if not cam_started then
            MenuFlow.start_cup_summary_camera_pulse()
        end
        log_info(string.format("Entered unified SELECT_CUP (%d total: %d original, %d mod custom)", #all_cups, cnt_orig, cnt_mod_custom))
    end, "SELECT_CUP")
end

function MenuFlow.handle_unified_cup_key(key, action)
    if UI.is_anim_blocking("SELECT_CUP") then return end
    if ml.time_now() < (App.input_unlock_time or 0) then return end

    -- Raw navigation / control keys so typing letters (W/A/S/D/Space) NEVER hijacks menu actions
    local raw_back   = (key == KEY.ESCAPE or key == PAD.B or key == PAD.BACK or key == PAD.START)
    local raw_left   = (key == KEY.LEFT or key == PAD.DPAD_LEFT)
    local raw_right  = (key == KEY.RIGHT or key == PAD.DPAD_RIGHT)
    local raw_up     = (key == KEY.UP or key == PAD.DPAD_UP)
    local raw_down   = (key == KEY.DOWN or key == PAD.DPAD_DOWN)
    local raw_accept = (key == KEY.RETURN or key == KEY.KP_ENTER or key == PAD.A)

    -- 0. Dismiss corrupt .modcup error modal if active
    if App.cup_parse_error_modal then
        if raw_accept or raw_back then
            App.cup_parse_error_modal = nil
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        end
        return
    end

    -- 0a. Handle missing Player Car Class cars confirmation modal (Corner Cases 4a & 4b)
    if App.cup_missing_cars_modal then
        local mm = App.cup_missing_cars_modal
        if raw_back then
            App.cup_missing_cars_modal = nil
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        if raw_accept then
            local target_cup = mm.cup
            App.cup_missing_cars_modal = nil
            if target_cup then
                MenuFlow.confirm_cup_into_setup(target_cup)
            end
        end
        return
    end

    -- 0b. Handle Delete Cup modal (confirm Yes/No, cannot-delete info, or deleted info)
    if App.cup_delete_modal then
        local dm = App.cup_delete_modal
        if dm.kind == "confirm" then
            if raw_back then
                App.cup_delete_modal = nil
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                return
            end
            if raw_left or raw_right or raw_up or raw_down then
                dm.choice = (dm.choice == 1) and 2 or 1
                ml.play_2d_sound(SFX.NAV, 100)
                return
            end
            if raw_accept then
                if dm.choice == 1 and dm.cup then
                    local target_cup = dm.cup
                    local prev_idx   = App.cup_sel_idx or 1
                    local ok = CupParser.soft_delete_mod_cup(target_cup)
                    if ok then
                        ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
                        local all_cups, cnt_orig, cnt_mod_custom = CupParser.build_unified_cup_list()
                        App.cup_all_list     = all_cups
                        App.cup_count_game   = cnt_orig
                        App.cup_count_mod    = cnt_mod_custom
                        App.mod_cups_count   = cnt_mod_custom
                        MenuFlow.rebuild_filtered_cups(nil)
                        local flist = App.cup_filtered_list or {}
                        if #flist > 0 then
                            App.cup_sel_idx  = clamp(prev_idx, 1, #flist)
                            App.cup_last_key = flist[App.cup_sel_idx] and flist[App.cup_sel_idx].cup_key or nil
                        else
                            App.cup_sel_idx  = 1
                            App.cup_last_key = nil
                        end
                        App.cup_track_scroll = 0
                        App.cup_delete_modal = {
                            kind  = "done",
                            title = Locale.t("cup_del_done_title"),
                            msg   = Locale.t("cup_del_done_msg", target_cup.name or target_cup.folder or "Cup"),
                            file  = target_cup.source_path or "",
                        }
                    else
                        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                        App.cup_delete_modal = {
                            kind  = "cannot",
                            title = Locale.t("cup_del_cannot_title"),
                            msg   = Locale.t("cup_del_failed_msg", target_cup.source_path or target_cup.folder or ""),
                            file  = "",
                        }
                    end
                else
                    App.cup_delete_modal = nil
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                end
            end
            return
        else
            if raw_accept or raw_back then
                App.cup_delete_modal = nil
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            end
            return
        end
    end

    -- 1. TAB / Gamepad Y -> cycle quick source filter (All -> Original Cups -> Mod Custom Cups -> All)
    if key == KEY.TAB or key == PAD.Y then
        local cur_f = App.cup_source_filter or "all"
        if cur_f == "all" then
            App.cup_source_filter = "original"
        elseif cur_f == "original" then
            App.cup_source_filter = "mod_custom"
        else
            App.cup_source_filter = "all"
        end
        local cnt = MenuFlow.rebuild_filtered_cups(nil)
        App.cup_track_scroll = 0
        if cnt == 0 then
            MenuFlow.play_boxslide_sfx()
        else
            ml.play_2d_sound(SFX.NAV, 100)
        end
        return
    end

    -- 2. Esc / B -> first clears active search filter; second (when empty) returns to GUI 20
    if raw_back then
        if (App.cup_search_text or "") ~= "" then
            App.cup_search_text = ""
            MenuFlow.rebuild_filtered_cups(App.cup_last_key)
            App.cup_track_scroll = 0
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        MenuFlow.stop_cup_summary_camera_pulse()
        MenuFlow.restore_cup_cam_saved_champ()
        UI.start_slide_out("SELECT_CUP", function()
            schedule_menu_transition(15, function()
                SettingsBackup.restore_cup_unlocks()
                SettingsBackup.restore_game_settings(false)
                App.state                  = "IDLE"
                App.idle_missing_gui_since = nil
                local entry_gui = App.get_entry_gui_id()
                if App.is_single_player then
                    App.gui2_remember = true
                    ml.set_game_mode(10)
                else
                    App.gui20_is_splitscreen = true
                    App.gui20_remember = true
                    ml.set_game_mode(15)
                end
                ml.open_gui(entry_gui)
                log_info("Returned from unified SELECT_CUP to GUI " .. tostring(entry_gui))
            end, "IDLE")
        end)
        return
    end

    -- 3. Backspace -> remove last character from search filter
    if key == KEY.BACKSPACE then
        local cur = App.cup_search_text or ""
        if #cur > 0 then
            App.cup_search_text = cur:sub(1, #cur - 1)
            local cnt = MenuFlow.rebuild_filtered_cups(nil)
            App.cup_track_scroll = 0
            if cnt == 0 then
                MenuFlow.play_boxslide_sfx()
            else
                ml.play_2d_sound(SFX.NAV, 75)
            end
        end
        return
    end

    local list = App.cup_filtered_list or {}

    -- 3b. Keyboard DEL -> Delete highlighted cup (read-only notice for Vanilla/cups/, Yes/No soft-delete for mod_cups/)
    if key == KEY.DELETE then
        local target = list[App.cup_sel_idx]
        if not target then
            MenuFlow.play_boxslide_sfx()
            return
        end
        local sp = target.source_path or ""
        if target.catalog == "stock" then
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            App.cup_delete_modal = {
                kind  = "cannot",
                title = Locale.t("cup_del_cannot_title"),
                msg   = Locale.t("cup_del_cannot_vanilla"),
                file  = "",
            }
            return
        end
        if string.lower(sp):sub(1, 5) ~= "mods/" then
            local disp_file = (sp ~= "") and sp or ("cups/" .. (target.folder or "cup") .. (target.is_modcup and ".modcup" or ".txt"))
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            App.cup_delete_modal = {
                kind  = "cannot",
                title = Locale.t("cup_del_cannot_title"),
                msg   = Locale.t("cup_del_cannot_cups_dir"),
                file  = disp_file,
            }
            return
        end
        ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        App.cup_delete_modal = {
            kind   = "confirm",
            choice = 2, -- Default to "No" for safety
            cup    = target,
            title  = Locale.t("cup_del_confirm_title"),
            msg    = Locale.t("cup_del_confirm_msg", target.name or target.folder or "Cup"),
            file   = sp,
        }
        return
    end

    -- 4. Left / Right -> switch between matched cups (plays boxslide.wav when 0 matches)
    local hdir = 0
    if raw_left then hdir = -1
    elseif raw_right then hdir = 1 end
    if hdir ~= 0 then
        if #list == 0 then
            MenuFlow.play_boxslide_sfx()
        elseif #list > 1 then
            App.cup_sel_idx      = ((App.cup_sel_idx - 1 + hdir) % #list) + 1
            App.cup_track_scroll = 0
            local sel_cup = list[App.cup_sel_idx]
            if sel_cup then App.cup_last_key = sel_cup.cup_key end
            ml.play_2d_sound(SFX.NAV, 100)
        end
        return
    end

    -- 5. Up / Down -> scroll highlighted cup's track preview list
    local vdir = 0
    if raw_up then vdir = -1
    elseif raw_down then vdir = 1 end
    if vdir ~= 0 then
        local cup = list[App.cup_sel_idx]
        local stage_count = (cup and cup.stages) and #cup.stages or 0
        local _, sh = ml.get_screen_size()
        local vis_rows = CupParser.get_mod_cup_visible_rows(sh or 1080)
        local max_scroll = math.max(0, stage_count - vis_rows)
        if max_scroll > 0 then
            local prev = App.cup_track_scroll or 0
            local next_s = clamp(prev + vdir, 0, max_scroll)
            if next_s ~= prev then
                App.cup_track_scroll = next_s
                ml.play_2d_sound(SFX.NAV, 100)
            end
        end
        return
    end

    -- 6. Enter / A -> confirm highlighted cup (cups with missing tracks are allowed into Pre-Start; corrupted .modcup shows error)
    if raw_accept then
        local parsed = list[App.cup_sel_idx]
        if not parsed then
            MenuFlow.play_boxslide_sfx()
            return
        end
        if parsed.parse_error then
            App.cup_parse_error_modal = {
                line   = parsed.parse_error.line or 1,
                reason = parsed.parse_error.reason or "",
                file   = parsed.source_path or parsed.folder or "",
            }
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        -- Re-parse fresh copy so original_stages baseline is clean (and catch external edits)
        local fresh = nil
        if parsed.is_modcup or parsed.source == "mod_custom" then
            fresh = CupParser.parse_from_modcup(parsed.source_path, parsed.folder, {
                source  = parsed.source,
                catalog = parsed.catalog,
                cup_key = parsed.cup_key,
            }) or parsed
            if fresh.parse_error then
                App.cup_parse_error_modal = {
                    line   = fresh.parse_error.line or 1,
                    reason = fresh.parse_error.reason or "",
                    file   = fresh.source_path or fresh.folder or "",
                }
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                return
            end
        elseif parsed.source == "native" then
            fresh = CupParser.parse(parsed.cup_id) or parsed
        else
            fresh = CupParser.parse_from_txt(parsed.source_path, parsed.folder, {
                source  = parsed.source,
                catalog = parsed.catalog,
                cup_key = parsed.cup_key,
            }) or parsed
        end

        -- Check Player Car Class availability before entering Difficulty / Car Selection (Corner Cases 4a & 4b)
        local p_eval = CustomCpuClasses.evaluate_cup_player_class(fresh)
        if p_eval.status == "all_missing" then
            fresh.player_class_forced_any = true
            fresh.player_class_forced_cr  = true
            local miss_str = table.concat(p_eval.missing_names or {}, ", ")
            App.cup_missing_cars_modal = {
                kind  = "none",
                cup   = fresh,
                title = Locale.t("cup_missing_cars_none_title"),
                msg   = Locale.t("cup_missing_cars_none_l1") .. "\n"
                     .. Locale.t("cup_missing_cars_none_l2") .. "\n"
                     .. Locale.t("cup_missing_cars_list", miss_str ~= "" and miss_str or (p_eval.label or "?")),
            }
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        elseif p_eval.status == "partial_missing" then
            fresh.player_class_forced_any = false
            fresh.player_class_forced_cr  = true
            local miss_str = table.concat(p_eval.missing_names or {}, ", ")
            App.cup_missing_cars_modal = {
                kind  = "partial",
                cup   = fresh,
                title = Locale.t("cup_missing_cars_partial_title"),
                msg   = Locale.t("cup_missing_cars_partial_l1") .. "\n"
                     .. Locale.t("cup_missing_cars_list", miss_str ~= "" and miss_str or (p_eval.label or "?")),
            }
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            return
        else
            fresh.player_class_forced_any = false
            fresh.player_class_forced_cr  = false
            MenuFlow.confirm_cup_into_setup(fresh)
        end
        return
    end

    -- 7. Keyboard typing -> live word filter on Cup Name
    local ch = MenuFlow.sdl_key_to_char(key, false)
    if ch then
        local cur = App.cup_search_text or ""
        if #cur < 36 then
            -- Avoid leading space
            if cur == "" and ch == " " then return end
            App.cup_search_text = cur .. ch
            local cnt = MenuFlow.rebuild_filtered_cups(nil)
            App.cup_track_scroll = 0
            if cnt == 0 then
                MenuFlow.play_boxslide_sfx()
            else
                ml.play_2d_sound(SFX.NAV, 65)
            end
        else
            MenuFlow.play_boxslide_sfx()
        end
    end
end

-- Initializes Player Car Class baseline & embedded cup player class (called on cup confirm AND Pre-Start reset)
function MenuFlow.init_cup_player_class(cup)
    ensure_car_catalog_scanned()
    CustomCpuClasses.load_once()
    CustomCpuClasses.cup_embedded_player_class = nil

    local base_player_class_idx = 1 -- ANY_CAR
    if cup and cup.is_modcup then
        if cup.player_class_forced_any then
            base_player_class_idx = 1
            cup.player_class_forced_cr = true
        elseif cup.player_class_mode == "CUSTOM" and cup.custom_player_class_def then
            local resolved, failed_zero = CustomCpuClasses.set_cup_embedded_player_class(cup.custom_player_class_def)
            if resolved then
                base_player_class_idx = CustomCpuClasses.get_player_embedded_idx() or 1
                if resolved.has_missing then
                    cup.player_class_forced_cr = true
                end
            else
                base_player_class_idx = 1
                if failed_zero then
                    cup.player_class_forced_any = true
                    cup.player_class_forced_cr  = true
                end
            end
        elseif cup.player_class_mode and cup.player_class_mode ~= "ANY_CAR" and cup.player_class_mode ~= "WILDCARD" then
            local p_eval = CustomCpuClasses.evaluate_cup_player_class(cup)
            if p_eval.status == "all_missing" then
                base_player_class_idx = 1
                cup.player_class_forced_any = true
                cup.player_class_forced_cr  = true
            else
                local raw_pidx = CustomCpuClasses.find_player_idx_by_mode(cup.player_class_mode) or 1
                base_player_class_idx = CustomCpuClasses.sanitize_player_class_idx(raw_pidx, cup)
                if p_eval.status == "partial_missing" then
                    cup.player_class_forced_cr = true
                end
            end
        end
    end

    App.opt_player_class_idx = base_player_class_idx
    return base_player_class_idx
end

function MenuFlow.confirm_cup_into_setup(fresh)
    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
    App.cup_source               = fresh.source or "native"
    App.cup_last_key             = fresh.cup_key
    App.selected_cup_id          = (fresh.source == "native") and (fresh.cup_id or 0) or -1
    App.cup_data                 = fresh
    App.saved_player_class_label = nil
    local miss_cnt = CupParser.recompute_missing_state(App.cup_data)
    MenuFlow.init_cup_player_class(App.cup_data)
    MenuFlow.stop_cup_summary_camera_pulse()
    MenuFlow.restore_cup_cam_saved_champ()
    UI.start_slide_out("SELECT_CUP", function()
        schedule_menu_transition(15, function()
            MenuFlow.reset_setup_nav_state(true)
            App.state                 = "SELECT_DIFFICULTY"
            App.native_gui_entered_at = ml.time_now()
            ml.set_game_mode(App.get_race_game_mode())
            if App.random_cars_setup_active then
                ml.enable_random_cars(true)
            end
            ml.open_gui(3)
            log_info(string.format("Confirmed cup '%s' (catalog=%s, mode=%d, missing=%d, pclass=%s, rand_cars=%s) -> GUI 3",
                tostring(App.cup_data.name), tostring(App.cup_data.catalog), App.get_race_game_mode(), miss_cnt,
                tostring(CustomCpuClasses.get_player_mode_id(App.opt_player_class_idx)),
                tostring(App.random_cars_setup_active)))
        end, "SELECT_DIFFICULTY")
    end)
end

-- Computes cup.baseline from the active Cup definition (.txt or .modcup) and applies all 8 rules to Pre-Start
function MenuFlow.apply_cup_baseline_to_prestart(cup, announce_fallbacks)
    local catalog = ensure_car_catalog_scanned()
    CustomCpuClasses.load_once()
    CustomCpuClasses.cup_embedded_class = nil

    App.has_superpro_cpu_cars      = catalog.has_superpro_cpu
    App.has_clockwork_carnage_cars = catalog.has_clockwork_rating
    App.point_schemes              = PointSchemes.build_list(cup and cup.points or nil, cup and cup.custom_points_name or nil)

    local base_game_mode         = GameModes.resolve(cup and cup.game_mode, true) or GameModes.DEFAULT
    local base_cpu_count         = UI.get_cup_default_cpus(cup)
    local base_laps              = 0
    local base_pickups           = (cup == nil or cup.pickups ~= false)
    local base_scheme_idx        = 1
    local base_allow_custom      = true
    local base_skins             = true
    local base_class_idx         = 1
    local base_player_class_idx  = MenuFlow.init_cup_player_class(cup)

    if cup and cup.is_modcup then
        -- Point system: built-in ID matches directly; CUSTOM / CUP_DEFAULT uses slot 1 (Cup Default)
        local pmode = cup.point_system_mode
        if pmode and pmode ~= "CUP_DEFAULT" and pmode ~= "CUSTOM" then
            for i = 1, #App.point_schemes do
                if App.point_schemes[i].id == pmode then
                    base_scheme_idx = i
                    break
                end
            end
        end

        base_allow_custom = (cup.cpu_car_pool == "custom")
        base_skins        = (cup.cpu_custom_skins ~= false)

        if cup.cpu_class_mode == "CUSTOM" and cup.custom_cpu_class_def then
            local resolved, failed_zero = CustomCpuClasses.set_cup_embedded_class(cup.custom_cpu_class_def)
            if resolved then
                base_class_idx = CustomCpuClasses.get_embedded_idx() or 1
                if resolved.all_custom then
                    base_allow_custom = true
                end
            else
                base_class_idx = 1
                if failed_zero and announce_fallbacks and ml.announce then
                    ml.announce(Locale.t("cup_embedded_class_fallback", cup.custom_cpu_class_def.name or "Cup Custom Class"), 5.5)
                end
            end
        else
            local raw_idx = CustomCpuClasses.find_idx_by_mode(cup.cpu_class_mode or "CUP_CLASSES") or 1
            if raw_idx == 10 and App.has_superpro_cpu_cars then
                base_allow_custom = true
            end
            local _, _, force_pool = CustomCpuClasses.resolve_effective_cpu_class(raw_idx, base_player_class_idx)
            if force_pool then
                base_allow_custom = true
            end
            App.opt_allow_custom = base_allow_custom
            base_class_idx = sanitize_cpu_class_idx(raw_idx)
        end
    end

    local baseline = {
        game_mode        = base_game_mode,
        cpu_count        = base_cpu_count,
        laps_override    = base_laps,
        scheme_idx       = base_scheme_idx,
        pickups          = base_pickups,
        player_class_idx = base_player_class_idx,
        cpu_class_idx    = base_class_idx,
        allow_custom     = base_allow_custom,
        cpu_custom_skins = base_skins,
    }
    if cup then
        cup.baseline = baseline
    end

    App.opt_game_mode        = baseline.game_mode
    App.opt_cpu_count        = baseline.cpu_count
    App.opt_laps_override    = baseline.laps_override
    App.opt_scheme_idx       = baseline.scheme_idx
    App.opt_pickups          = baseline.pickups
    App.opt_player_class_idx = baseline.player_class_idx
    App.opt_allow_custom     = baseline.allow_custom
    App.opt_cpu_class_idx    = baseline.cpu_class_idx
    App.opt_cpu_custom_skins = baseline.cpu_custom_skins
    return baseline
end

-- Randomizes each human player's car strictly from the active Player Car Class pool (used when RVGL Random Cars is ON)
function MenuFlow.randomize_players_from_pool(cup, pclass_idx)
    local pool = CustomCpuClasses.get_player_allowed_pool(pclass_idx, cup)
    local candidates = {}
    if not pool.unrestricted and #(pool.models or {}) > 0 then
        for _, mid in ipairs(pool.models) do
            candidates[#candidates + 1] = mid
        end
    else
        local total = (ml.get_total_car_models_count and ml.get_total_car_models_count()) or 0
        for mid = 0, total - 1 do
            if not ml.is_car_model_unlocked or ml.is_car_model_unlocked(mid) == true then
                candidates[#candidates + 1] = mid
            end
        end
        if #candidates == 0 then
            candidates[1] = 0
        end
    end

    -- Fisher-Yates shuffle so Split-Screen players get unique cars whenever pool size permits
    for i = #candidates, 2, -1 do
        local j = math.random(1, i)
        candidates[i], candidates[j] = candidates[j], candidates[i]
    end

    for p = 1, App.player_count do
        local hp = App.human_players[p]
        if hp then
            local pick_mid = candidates[((p - 1) % #candidates) + 1] or 0
            hp.model_id = pick_mid
            hp.skin_id  = 0
            if not ml.is_in_race() then
                if ml.set_frontend_selected_carbox then
                    ml.set_frontend_selected_carbox(p, pick_mid)
                end
                if ml.set_frontend_selected_skin then
                    ml.set_frontend_selected_skin(p, 0)
                end
            end
        end
    end
    log_info(string.format("Randomized %d player car(s) from pool '%s' (%d candidates)",
        App.player_count, tostring(pool.label), #candidates))
end

function MenuFlow.open_prestart_from_gui6(from_random_cars)
    SettingsBackup.restore_temp_player_car_locks()
    App.gui5_entered_at    = nil
    App.gui5_locks_applied = false
    ml.enable_random_cars(false)

    -- Capture finalized player(s) before dismissing GUI 6
    App.human_players = {}
    for p = 1, App.player_count do
        local mid  = ml.get_frontend_selected_carbox(p)
        if mid == nil and p == 1 then mid = ml.get_frontend_selected_carbox(0) end
        local skin = ml.get_frontend_selected_skin(p)
        if skin == nil and p == 1 then skin = ml.get_frontend_selected_skin(0) end
        local name = ml.get_player_name(p)
        if (not name or trim(name) == "") and p == 1 then name = ml.get_player_name(0) end
        if (not name or trim(name) == "") and p == 1 and ml.get_current_profile_name then
            name = ml.get_current_profile_name()
        end
        if not name or trim(name) == "" then name = "Player " .. tostring(p) end
        App.human_players[p] = {
            player_id = p,
            name      = name,
            model_id  = mid or 0,
            skin_id   = skin or 0,
        }
    end
    App.difficulty                 = ml.get_race_difficulty() or 1
    App.setup_player_idx           = App.player_count
    App.cars_advancing_next_player = false
    App.gui5_opened_from_lua       = false
    App.gui4_opened_from_lua       = false
    App.expecting_native_gui       = nil
    App.expecting_native_since     = nil
    App.expecting_recovery_sent    = false
    App.car_search_active_until    = nil

    -- Pre-fill Pre-Start Settings directly from the selected Cup definition (.txt or .modcup)
    -- on first entry for this cup; preserve unsaved edits if returning after changing cars/names/difficulty.
    local cup = App.cup_data
    if not App.prestart_initialized then
        MenuFlow.apply_cup_baseline_to_prestart(cup, true)
        App.prestart_initialized = true
    else
        local pcount  = math.max(1, tonumber(App.player_count) or 1)
        local min_cpu = App.get_min_cpu_count()
        local max_cpu = math.max(min_cpu, MAX_TOTAL_CARS - pcount)
        App.opt_cpu_count        = clamp(App.opt_cpu_count or min_cpu, min_cpu, max_cpu)
        App.opt_cpu_class_idx    = sanitize_cpu_class_idx(App.opt_cpu_class_idx)
        App.opt_player_class_idx = CustomCpuClasses.sanitize_player_class_idx(App.opt_player_class_idx, cup)
    end

    if from_random_cars then
        MenuFlow.randomize_players_from_pool(cup, App.opt_player_class_idx)
    end

    local miss_cnt = CupParser.recompute_missing_state(cup)
    local has_unresolved = (miss_cnt > 0) or (#(cup and cup.stages or {}) == 0)
    local cars_ok = select(1, CustomCpuClasses.validate_human_players(App.human_players, App.opt_player_class_idx, cup))
    if has_unresolved then
        App.prestart_cursor = 9
    elseif not cars_ok then
        App.prestart_cursor = 5
    else
        App.prestart_cursor = 1
    end
    App.prestart_mode               = "RIGHT_MENU"
    App.prestart_action_col         = 1
    App.prestart_track_cursor       = 1
    App.prestart_track_scroll       = 0
    App.prestart_action_idx         = 1
    App.prestart_reset_choice       = 2
    App.prestart_editor             = nil
    App.prestart_save_form          = nil
    App.prestart_save_block_reasons = nil
    App.prestart_save_overwrite     = nil
    App.prestart_save_success       = nil

    MenuFlow.cancel_pending_transition()
    MenuFlow.cancel_prevmenu_repair()
    App.native_gui_missing_since = nil
    App.difficulty_confirmed     = false
    ml.close_gui()
    App.last_close_gui_time = ml.time_now() or 0
    App.state = "PRE_START_SETTINGS"
    App.input_unlock_time = ml.time_now() + 0.25
    UI.start_slide_in("PRE_START_SETTINGS")
end

function MenuFlow.update_frontend()
    local gui = ml.get_gui()
    local now = ml.time_now() or 0

    if gui ~= nil and gui >= 0 then
        App.last_non_neg_gui = gui
        -- Track Split-Screen (GUI 19) vs Online Multiplayer (GUI 18 -> GUI 20 without GUI 19)
        if gui == 19 then
            App.gui20_is_splitscreen = true
        elseif gui == 18 or gui == 2 or gui == 0 then
            App.gui20_is_splitscreen = false
        end
    end

    if gui == 0 and App.state == "IDLE" then
        App.menu_stack_dirty       = false
        App.idle_missing_gui_since = nil
        if ml.get_gui_pos then
            local gx, gy = ml.get_gui_pos()
            if gx ~= nil and gy ~= nil then
                if gx >= -50 and gx <= 700 and gy >= -50 and gy <= 520 then
                    SettingsBackup.gui0_normal_pos = { x = gx, y = gy }
                elseif SettingsBackup.gui0_normal_pos and ml.set_gui_pos then
                    ml.set_gui_pos(SettingsBackup.gui0_normal_pos.x, SettingsBackup.gui0_normal_pos.y)
                end
            end
        end
    end

    -- 1. Inject native Championship button onto GUI 20 (Multi-Player Mode Menu) — ONLY in Local Split-Screen!
    -- In Online Multiplayer (GUI 18 -> GUI 20 without GUI 19), do NOT add Championship at all.
    -- IMPORTANT: Never wipe App.gui20_response_id when leaving Split-Screen GUI 20! Also apply targeted
    -- gui_override ONLY while our injected Championship button is highlighted so RVGL's native
    -- GUI 2 btn[1] handler never runs concurrently and leaves is_in_loading_screen() stuck true.
    if gui == 20 and App.state == "IDLE" and MenuFlow.is_gui20_splitscreen() then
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
        local on_champ = (ml.get_current_gui_selected_response() == App.gui20_response_id)
        App.gui20_remember = on_champ
        SettingsBackup.set_gui20_override(on_champ)
    else
        if App.gui20_injected then
            App.gui20_injected = false
        end
        if gui == 20 and not MenuFlow.is_gui20_splitscreen() then
            App.gui20_response_id = -1
            App.gui20_remember    = false
        end
        if SettingsBackup.gui20_override then
            SettingsBackup.set_gui20_override(false)
        end
    end

    -- 1a. Inject "Custom Championship" button onto GUI 2 (Start Race Menu) for Single Player
    -- Uses a non-colliding donor button (never {0, 0}, preserving full cargame_mode.lua coexistence),
    -- restores the donor string immediately upon leaving GUI 2, and applies targeted gui2_override
    -- ONLY while "Custom Championship" is highlighted.
    if gui == 2 and App.state == "IDLE" then
        if not App.gui2_injected then
            local label = Locale.t("gui2_custom_champ")
            local donor = MenuFlow.find_gui2_donor_button(label)
            if donor then
                local orig = ml.read_string(donor.sid, donor.slots)
                if orig ~= nil then
                    SettingsBackup.gui2_str_backup = {
                        string_id     = donor.sid,
                        original_text = orig,
                        slots         = donor.slots,
                    }
                    ml.replace_string(donor.sid, label, donor.slots)
                    App.gui2_response_id = ml.get_current_gui_buttons_count() or 6
                    ml.add_gui_button_to_current_gui(donor.gui, donor.btn)
                    if ml.refresh_current_gui_size then
                        ml.refresh_current_gui_size()
                    end
                    App.gui2_injected = true
                    if App.gui2_remember then
                        ml.set_current_gui_selected_response(App.gui2_response_id)
                    end
                end
            end
        end
        local on_custom_champ = (App.gui2_injected and App.gui2_response_id >= 0
            and ml.get_current_gui_selected_response() == App.gui2_response_id)
        App.gui2_remember = on_custom_champ
        SettingsBackup.set_gui2_override(on_custom_champ)
    else
        if App.gui2_injected then
            App.gui2_injected = false
        end
        if SettingsBackup.gui2_str_backup then
            SettingsBackup.restore_gui2_patch()
        end
        if SettingsBackup.gui2_override then
            SettingsBackup.set_gui2_override(false)
        end
    end

    -- 1b. Transitioning watchdog: guarantee TRANSITIONING can never hang permanently
    if App.state == "TRANSITIONING" then
        if App.transition_started_at and (now - App.transition_started_at) > 0.75 then
            local fb = App.transition_fallback_fn
            log_info("WARNING: Transition watchdog fired for target=" .. tostring(App.transition_target))
            MenuFlow.cancel_pending_transition()
            if fb then
                fb()
            else
                SettingsBackup.restore_cup_unlocks()
                SettingsBackup.set_track_sfx_muted(false)
                SettingsBackup.restore_game_settings(false)
                App.state = "IDLE"
                ml.set_game_mode(App.is_single_player and 10 or 15)
                ml.open_gui(App.get_entry_gui_id())
            end
        end
        return
    end

    -- 1c. Unified SELECT_CUP: wait until cam_gui actually opens (or 0.35s safety cap) before closing,
    -- preserve frame color throughout the pulse, and immediately suppress any stray native GUI.
    if App.state == "SELECT_CUP" then
        if App.cup_cam_pulse_active then
            if App.cup_cam_saved_color ~= nil and ml.set_gui_color then
                ml.set_gui_color(App.cup_cam_saved_color)
            end
            local cam_gui = App.cup_cam_pulse_gui or MenuFlow.CUP_SELECT_CAM_GUI_ID
            if cam_gui and gui == cam_gui then
                if App.cup_cam_pulse_target_cid ~= nil and ml.set_frontend_selected_championship then
                    ml.set_frontend_selected_championship(App.cup_cam_pulse_target_cid)
                end
                App.cup_cam_pulse_hold = (App.cup_cam_pulse_hold or 0) - 1
                if App.cup_cam_pulse_hold < 0 then
                    MenuFlow.stop_cup_summary_camera_pulse()
                end
            elseif (now - (App.cup_cam_pulse_started_at or now)) >= 0.35 then
                MenuFlow.stop_cup_summary_camera_pulse()
            end
        elseif gui ~= -1 then
            ml.close_gui()
            App.last_close_gui_time = now
            ml.set_game_mode(App.get_race_game_mode())
        end
        return
    end

    -- 1d. Pre-Start Settings: immediately suppress any stray native GUI
    if App.state == "PRE_START_SETTINGS" then
        if gui ~= -1 then
            ml.close_gui()
            App.last_close_gui_time = now
        end
        return
    end

    -- 2. Track progression from Difficulty -> Names -> Cars -> Intercept GUI 6 (forward & reversed per-player)
    if App.state == "SELECT_DIFFICULTY" then
        if App.expecting_native_gui == 3 then
            -- Returning from Player 1's GUI 4 via Esc -> must land on GUI 3 (never GUI 5 or GUI 20)
            local elapsed = now - (App.expecting_native_since or now)
            if gui == 3 then
                App.expecting_native_gui     = nil
                App.expecting_native_since   = nil
                App.expecting_recovery_sent  = false
                App.gui4_opened_from_lua     = false
                App.native_gui_seen_open     = true
                App.difficulty_confirmed     = false
                App.native_gui_missing_since = nil
                App.setup_player_idx         = 1
            elseif gui == 4 then
                local wait_s = App.expecting_recovery_sent and 2.0 or (App.gui4_opened_from_lua and 0.06 or 0.20)
                if elapsed >= wait_s then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(3)
                    log_info("Recovered P1 GUI 4 Esc (stuck on GUI 4) -> GUI 3")
                end
            elseif gui == -1 then
                local wait_s = App.expecting_recovery_sent and 2.0 or (App.gui4_opened_from_lua and 0.12 or 1.4)
                if elapsed >= wait_s then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(3)
                    log_info("Recovered P1 GUI 4 Esc (stalled at gui=-1) -> GUI 3")
                end
            else
                -- Corrupted Menu[4].PrevMenu jumped to GUI 5/24/20/2/0 -> immediately force GUI 3
                if (not App.expecting_recovery_sent) or elapsed >= 0.5 then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.menu_stack_dirty        = true
                    SettingsBackup.set_track_sfx_muted(false)
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(3)
                    log_info("Redirected P1 GUI 4 Esc (corrupted PrevMenu gui=" .. tostring(gui) .. ") -> GUI 3")
                end
            end
            return
        end

        if gui == 3 then
            App.native_gui_seen_open     = true
            App.difficulty_confirmed     = false
            App.native_gui_missing_since = nil
            App.setup_player_idx         = 1
        elseif gui == 4 then
            App.state                    = "SELECT_NAMES"
            App.setup_player_idx         = 1
            App.gui4_opened_from_lua     = false
            App.difficulty_confirmed     = false
            App.native_gui_seen_open     = true
            App.native_gui_entered_at    = now
            App.native_gui_missing_since = nil
        elseif gui == 5 or gui == 24 then
            App.state                    = "SELECT_CARS"
            App.difficulty_confirmed     = false
            App.native_gui_seen_open     = true
            App.native_gui_entered_at    = now
            App.native_gui_missing_since = nil
            SettingsBackup.set_track_sfx_muted(true)
        elseif gui == -1 then
            if App.difficulty_confirmed then
                -- Normal RVGL camera glide from GUI 3 -> GUI 4 after accepting difficulty
                App.native_gui_missing_since = App.native_gui_missing_since or now
                if (now - App.native_gui_missing_since) > 2.5 then
                    App.native_gui_missing_since = nil
                    App.difficulty_confirmed     = false
                    App.gui4_opened_from_lua     = true
                    App.menu_stack_dirty         = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(4)
                    log_info("Recovered stuck GUI 3 -> GUI 4 glide -> opened GUI 4")
                end
            else
                -- GUI 3 dismissed to PrevMenu == -1 on rapid Esc: return directly to SELECT_CUP
                App.native_gui_missing_since = App.native_gui_missing_since or now
                if (App.native_gui_seen_open and (now - App.native_gui_missing_since) >= 0.12)
                    or ((not App.native_gui_seen_open) and (now - (App.native_gui_entered_at or now)) >= 1.2) then
                    log_info("Recovered GUI 3 dismissal (gui=-1) -> unified SELECT_CUP")
                    MenuFlow.enter_cup_selection(true, true)
                end
            end
        elseif gui == 0 or gui == 2 or gui == 18 or gui == 19 or gui == 20 then
            if App.native_gui_seen_open and not App.difficulty_confirmed then
                -- Stale PrevMenu jumped GUI 3 back to GUI 20/0 on Esc: redirect cleanly to SELECT_CUP
                log_info("Redirected GUI 3 Esc jump (gui=" .. tostring(gui) .. ") -> unified SELECT_CUP")
                MenuFlow.enter_cup_selection(true, true)
            elseif (now - (App.native_gui_entered_at or now)) >= 0.5 then
                SettingsBackup.restore_cup_unlocks()
                SettingsBackup.set_track_sfx_muted(false)
                SettingsBackup.restore_game_settings(false)
                MenuFlow.reset_setup_nav_state(true)
                App.state = "IDLE"
            end
        end
        return
    end

    if App.state == "SELECT_NAMES" then
        if App.expecting_native_gui == 4 then
            -- Returning from GUI 5 via Esc -> must land on GUI 4 for the same player
            local elapsed = now - (App.expecting_native_since or now)
            if gui == 4 then
                App.expecting_native_gui     = nil
                App.expecting_native_since   = nil
                App.expecting_recovery_sent  = false
                App.gui5_opened_from_lua     = false
                App.native_gui_seen_open     = true
                App.native_gui_missing_since = nil
            elseif gui == 5 or gui == 24 then
                local wait_s = App.expecting_recovery_sent and 2.0 or (App.gui5_opened_from_lua and 0.06 or 0.18)
                if elapsed >= wait_s then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.gui4_opened_from_lua    = true
                    App.gui5_opened_from_lua    = false
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(4)
                    log_info(string.format("Recovered P%d GUI 5 Esc (stuck on GUI %d) -> GUI 4", App.setup_player_idx or 1, gui))
                end
            elseif gui == -1 then
                local wait_s = App.expecting_recovery_sent and 2.0 or (App.gui5_opened_from_lua and 0.12 or 1.6)
                if elapsed >= wait_s then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.gui4_opened_from_lua    = true
                    App.gui5_opened_from_lua    = false
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(4)
                    log_info(string.format("Recovered P%d GUI 5 Esc (stalled at gui=-1) -> GUI 4", App.setup_player_idx or 1))
                end
            else
                if (not App.expecting_recovery_sent) or elapsed >= 0.5 then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.gui4_opened_from_lua    = true
                    App.gui5_opened_from_lua    = false
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(4)
                    log_info(string.format("Redirected P%d GUI 5 Esc (unexpected gui=%d) -> GUI 4", App.setup_player_idx or 1, gui))
                end
            end
            return
        end

        if gui == 4 then
            App.native_gui_seen_open     = true
            App.native_gui_missing_since = nil
            if App.gui5_locks_applied or SettingsBackup.player_car_unlocks_cache then
                SettingsBackup.restore_temp_player_car_locks()
                App.gui5_locks_applied = false
                App.gui5_entered_at    = nil
            end
        elseif gui == 6 then
            -- RVGL Random Cars skipped GUI 5 directly to GUI 6 -> randomize players from allowed pool & enter Pre-Start
            MenuFlow.open_prestart_from_gui6(App.random_cars_setup_active == true)
            return
        elseif gui == 5 or gui == 24 then
            App.state                    = "SELECT_CARS"
            App.gui5_opened_from_lua     = false
            App.cars_advancing_next_player = false
            App.native_gui_seen_open     = true
            App.native_gui_entered_at    = now
            App.native_gui_missing_since = nil
            App.gui5_entered_at          = (gui == 5) and now or nil
            App.gui5_locks_applied       = false
            SettingsBackup.set_track_sfx_muted(true)
        elseif gui == 3 then
            App.state                    = "SELECT_DIFFICULTY"
            App.setup_player_idx         = 1
            App.gui4_opened_from_lua     = false
            App.native_gui_seen_open     = true
            App.native_gui_entered_at    = now
            App.native_gui_missing_since = nil
            App.difficulty_confirmed     = false
        elseif gui == -1 then
            App.native_gui_missing_since = App.native_gui_missing_since or now
            if (now - App.native_gui_missing_since) > 2.5 then
                App.native_gui_missing_since = nil
                App.native_gui_seen_open     = false
                App.native_gui_entered_at    = now
                ml.set_game_mode(App.get_race_game_mode())
                if (not App.is_single_player) and (App.setup_player_idx or 1) > 1 then
                    App.gui4_opened_from_lua = true
                    ml.open_gui(4)
                    log_info("Recovered stuck SELECT_NAMES (gui=-1, P" .. tostring(App.setup_player_idx) .. ") -> GUI 4")
                else
                    App.state                = "SELECT_DIFFICULTY"
                    App.setup_player_idx     = 1
                    App.difficulty_confirmed = false
                    ml.open_gui(3)
                    log_info("Recovered stuck SELECT_NAMES (gui=-1) -> GUI 3")
                end
            end
        elseif gui == 0 or gui == 2 or gui == 18 or gui == 19 or gui == 20 then
            SettingsBackup.restore_cup_unlocks()
            SettingsBackup.set_track_sfx_muted(false)
            SettingsBackup.restore_game_settings(false)
            MenuFlow.reset_setup_nav_state(true)
            App.state = "IDLE"
        end
        return
    end

    if App.state == "SELECT_CARS" then
        if gui == 5 and ml.get_car_search then
            local cs = ml.get_car_search() or ""
            if cs ~= "" then
                App.car_search_active_until = now + 0.15
            end
        end

        if App.expecting_native_gui == 5 then
            -- Returning from Player (p+1)'s GUI 4 via Esc -> must land on previous player's GUI 5
            local elapsed = now - (App.expecting_native_since or now)
            if gui == 5 or gui == 24 then
                App.expecting_native_gui     = nil
                App.expecting_native_since   = nil
                App.expecting_recovery_sent  = false
                App.native_gui_seen_open     = true
                App.native_gui_missing_since = nil
            elseif gui == 4 then
                local wait_s = App.expecting_recovery_sent and 2.0 or 0.25
                if elapsed >= wait_s then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.gui5_opened_from_lua    = true
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(5)
                    log_info(string.format("Recovered P%d<-P%d GUI 4 Esc (stuck on GUI 4) -> GUI 5",
                        App.setup_player_idx or 1, (App.setup_player_idx or 1) + 1))
                end
            elseif gui == -1 then
                local wait_s = App.expecting_recovery_sent and 2.0 or 1.8
                if elapsed >= wait_s then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.gui5_opened_from_lua    = true
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(5)
                    log_info(string.format("Recovered P%d<-P%d GUI 4 Esc (stalled at gui=-1) -> GUI 5",
                        App.setup_player_idx or 1, (App.setup_player_idx or 1) + 1))
                end
            else
                if (not App.expecting_recovery_sent) or elapsed >= 0.5 then
                    App.expecting_recovery_sent = true
                    App.expecting_native_since  = now
                    App.gui5_opened_from_lua    = true
                    App.menu_stack_dirty        = true
                    ml.set_game_mode(App.get_race_game_mode())
                    ml.open_gui(5)
                    log_info(string.format("Redirected P%d<-P%d GUI 4 Esc (unexpected gui=%d) -> GUI 5",
                        App.setup_player_idx or 1, (App.setup_player_idx or 1) + 1, gui))
                end
            end
            return
        end

        if gui == 5 or gui == 24 then
            App.native_gui_seen_open     = true
            App.native_gui_missing_since = nil
            if gui == 5 then
                App.gui5_entered_at = App.gui5_entered_at or now
                local pool = CustomCpuClasses.get_player_allowed_pool(App.opt_player_class_idx, App.cup_data)
                if (not pool.unrestricted) and #(pool.models or {}) > 0 then
                    -- Wait 50ms after entering GUI 5 so additional_unlocks.lua's 10ms GUI 4 timer and
                    -- first_frame rule evaluation finish on real profile unlocks before applying temp locks.
                    if (now - App.gui5_entered_at) >= 0.05 then
                        if not App.gui5_locks_applied then
                            SettingsBackup.apply_temp_player_car_locks(pool.model_set)
                            App.gui5_locks_applied = true
                            local cur_mid = ml.get_frontend_selected_carbox and ml.get_frontend_selected_carbox(0) or nil
                            if cur_mid == nil or not pool.model_set[cur_mid] then
                                if ml.set_frontend_selected_carbox then
                                    ml.set_frontend_selected_carbox(0, pool.models[1])
                                end
                            end
                        else
                            local cur_mid = ml.get_frontend_selected_carbox and ml.get_frontend_selected_carbox(0) or nil
                            if cur_mid ~= nil and not pool.model_set[cur_mid] then
                                SettingsBackup.apply_temp_player_car_locks(pool.model_set)
                                if ml.set_frontend_selected_carbox then
                                    ml.set_frontend_selected_carbox(0, pool.models[1])
                                end
                            end
                        end
                    end
                else
                    if App.gui5_locks_applied or SettingsBackup.player_car_unlocks_cache then
                        SettingsBackup.restore_temp_player_car_locks()
                        App.gui5_locks_applied = false
                    end
                end
            end
        elseif gui == 6 then
            MenuFlow.open_prestart_from_gui6(false)
            return
        elseif gui == 4 then
            SettingsBackup.restore_temp_player_car_locks()
            App.gui5_entered_at    = nil
            App.gui5_locks_applied = false
            if App.cars_advancing_next_player then
                App.cars_advancing_next_player = false
                App.setup_player_idx = math.min(App.player_count, (App.setup_player_idx or 1) + 1)
                log_info("Split-screen advancing to Player " .. tostring(App.setup_player_idx) .. " Name Entry (GUI 4)")
            end
            App.state                    = "SELECT_NAMES"
            App.gui5_opened_from_lua     = false
            App.native_gui_seen_open     = true
            App.native_gui_entered_at    = now
            App.native_gui_missing_since = nil
            SettingsBackup.set_track_sfx_muted(false)
        elseif gui == -1 then
            if App.cars_advancing_next_player and (App.gui5_locks_applied or SettingsBackup.player_car_unlocks_cache) then
                SettingsBackup.restore_temp_player_car_locks()
                App.gui5_entered_at    = nil
                App.gui5_locks_applied = false
            end
            App.native_gui_missing_since = App.native_gui_missing_since or now
            if (now - App.native_gui_missing_since) > 2.5 then
                SettingsBackup.restore_temp_player_car_locks()
                App.gui5_entered_at          = nil
                App.gui5_locks_applied       = false
                App.native_gui_missing_since = nil
                App.state                    = "SELECT_NAMES"
                App.gui4_opened_from_lua     = true
                App.native_gui_seen_open     = false
                App.native_gui_entered_at    = now
                SettingsBackup.set_track_sfx_muted(false)
                ml.set_game_mode(App.get_race_game_mode())
                ml.open_gui(4)
                log_info("Recovered stuck SELECT_CARS (gui=-1) -> GUI 4")
            end
        elseif gui == 0 or gui == 2 or gui == 18 or gui == 19 or gui == 20 then
            SettingsBackup.restore_temp_player_car_locks()
            SettingsBackup.restore_cup_unlocks()
            SettingsBackup.set_track_sfx_muted(false)
            SettingsBackup.restore_game_settings(false)
            MenuFlow.reset_setup_nav_state(true)
            App.state = "IDLE"
        end
        return
    end

    -- 3. IDLE safety net: if PrevMenu corruption stranded the player at gui == -1 after leaving GUI 20/19/18/2
    if App.state == "IDLE" and App.menu_stack_dirty then
        local gmode = ml.get_game_mode and ml.get_game_mode() or 10
        local from_mp_stack = (App.last_non_neg_gui == 20 or App.last_non_neg_gui == 19
            or App.last_non_neg_gui == 18 or App.last_non_neg_gui == 2)
        if gui == -1 and from_mp_stack and (gmode == 10 or gmode == 15 or gmode == 2) then
            App.idle_missing_gui_since = App.idle_missing_gui_since or now
            if (now - App.idle_missing_gui_since) > 2.5 then
                App.idle_missing_gui_since = nil
                App.menu_stack_dirty       = false
                ml.open_gui(0)
                log_info("Recovered stranded IDLE frontend (gui=-1 after GUI " .. tostring(App.last_non_neg_gui) .. ") -> GUI 0")
            end
        else
            App.idle_missing_gui_since = nil
        end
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
        if ml.get_gui_pos then
            local gx, gy = ml.get_gui_pos()
            if gx ~= nil and gy ~= nil then
                if gx >= -50 and gx <= 700 and gy >= -50 and gy <= 520 then
                    SettingsBackup.gui1_normal_pos = { x = gx, y = gy }
                elseif SettingsBackup.gui1_normal_pos and ml.set_gui_pos then
                    ml.set_gui_pos(SettingsBackup.gui1_normal_pos.x, SettingsBackup.gui1_normal_pos.y)
                end
            end
        end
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

-- Post-race GUI 1 button string_ids to grey out & disable during WAITING_FOR_CONFIRM:
-- 124 = Next Track, 136 = Restart Race, 139 = View Replay
MenuFlow.POST_RACE_BLOCKED_GUI1_SIDS = {
    [124] = true,
    [136] = true,
    [139] = true,
}

function MenuFlow.update_post_race_pause_menu()
    if App.state ~= "WAITING_FOR_CONFIRM" or not ml.is_in_race() then
        SettingsBackup.restore_post_race_pause_buttons()
        App.post_race_gui1_last_dir = 1
        return
    end

    local gui = ml.get_gui and ml.get_gui() or -1
    if gui ~= 1 then
        SettingsBackup.restore_post_race_pause_buttons()
        App.post_race_gui1_last_dir = 1
        return
    end

    if not ml.replace_gui_button then return end

    local is_first_pass = (SettingsBackup.post_race_gui1_btns_backup == nil)
    if is_first_pass then
        local backup = {}
        local raw_diag = {}
        -- Scan RAW Menu[1] slots (which include hidden/conditional buttons such as View Replay / Save Replay)
        -- instead of visible button indices, so ml.replace_gui_button targets the exact slot for View Replay!
        for k = 0, 31 do
            local sid = get_gui_button_str_id(1, k)
            if sid ~= nil and sid >= 0 then
                local raw_txt = ml.read_string and (ml.read_string(sid) or "") or ""
                local should_block = (MenuFlow.POST_RACE_BLOCKED_GUI1_SIDS[sid] == true)
                if not should_block and raw_txt ~= "" then
                    local txt = raw_txt:lower()
                    if txt:find("restart race", 1, true) or txt:find("next track", 1, true) or txt:find("view replay", 1, true) then
                        should_block = true
                    end
                end
                local orig_sel = (not ml.get_gui_button_selectable) or (ml.get_gui_button_selectable(1, k) ~= false)
                if should_block then
                    backup[#backup + 1] = { idx = k, sid = sid, selectable = orig_sel }
                    local ok = ml.replace_gui_button(1, k, sid, false)
                    local after_sel = ml.get_gui_button_selectable and ml.get_gui_button_selectable(1, k)
                    raw_diag[#raw_diag + 1] = string.format("raw[%d]%d:'%s'(BLOCKED ok=%s sel:%s->%s)",
                        k, sid, raw_txt, tostring(ok), tostring(orig_sel), tostring(after_sel))
                else
                    raw_diag[#raw_diag + 1] = string.format("raw[%d]%d:'%s'(sel=%s)",
                        k, sid, raw_txt, tostring(orig_sel))
                end
            end
        end
        SettingsBackup.post_race_gui1_btns_backup = backup
        if #raw_diag > 0 then
            log_info("Post-race RAW GUI 1 slots: " .. table.concat(raw_diag, ", "))
        end
    else
        -- Re-assert selectable=false on our tracked raw slots in case RVGL refreshes View Replay dynamically
        for _, b in ipairs(SettingsBackup.post_race_gui1_btns_backup) do
            local cur_sel = (not ml.get_gui_button_selectable) or (ml.get_gui_button_selectable(1, b.idx) ~= false)
            if cur_sel then
                ml.replace_gui_button(1, b.idx, b.sid, false)
            end
        end
    end

    -- Safety net: if cursor ever lands on a blocked visible button (e.g. initial highlight), step cleanly in last_dir
    if ml.get_current_gui_buttons_count and ml.get_current_gui_button_string_id
        and ml.get_current_gui_selected_response and ml.set_current_gui_selected_response then
        local cnt = ml.get_current_gui_buttons_count() or 0
        local sel = ml.get_current_gui_selected_response()
        if cnt > 0 and sel ~= nil and sel >= 0 and sel < cnt then
            local sid = ml.get_current_gui_button_string_id(sel)
            local on_blocked = (sid ~= nil and MenuFlow.POST_RACE_BLOCKED_GUI1_SIDS[sid] == true)
            if on_blocked then
                local step = ((App.post_race_gui1_last_dir or 1) < 0) and -1 or 1
                for offset = 1, cnt do
                    local cand = (sel + offset * step) % cnt
                    local csid = ml.get_current_gui_button_string_id(cand)
                    local cblk = (csid ~= nil and MenuFlow.POST_RACE_BLOCKED_GUI1_SIDS[csid] == true)
                    local csel = (not ml.get_current_gui_button_selectable) or (ml.get_current_gui_button_selectable(cand) ~= false)
                    if not cblk and csel then
                        ml.set_current_gui_selected_response(cand)
                        break
                    end
                end
            end
        end
    end
end

function MenuFlow.is_custom_frontend_selected()
    if ml.get_selected_frontend and ml.get_level_folder then
        local fe_id = ml.get_selected_frontend()
        if fe_id ~= nil then
            local fe_folder = ml.get_level_folder(fe_id)
            if fe_folder and fe_folder ~= "" then
                return string.lower(fe_folder) ~= "frontend"
            end
        end
    end
    return false
end

function MenuFlow.find_current_gui1_quit_button()
    if not ml.get_current_gui_buttons_count or not ml.get_current_gui_button_string_id then
        return nil
    end
    local cnt = ml.get_current_gui_buttons_count() or 0
    for i = 0, cnt - 1 do
        local sid = ml.get_current_gui_button_string_id(i)
        if sid == 138 then
            return i
        end
    end
    for i = cnt - 1, 0, -1 do
        local sid = ml.get_current_gui_button_string_id(i)
        if sid and sid >= 0 and ml.read_string then
            local txt = (ml.read_string(sid) or ""):lower()
            if txt:find("quit", 1, true) or txt:find("wyjsc", 1, true) or txt:find("exit", 1, true) then
                return i
            end
        end
    end
    return (cnt > 0) and (cnt - 1) or nil
end

function MenuFlow.is_native_podium_quit_armed()
    return ml.is_in_race()
        and App.state == "POST_RACE_FINAL"
        and App.stage_index > #(App.stages or {})
        and MenuFlow.is_custom_frontend_selected()
        and (ml.time_now() or 0) >= (App.input_unlock_time or 0)
        and not UI.is_anim_blocking("POST_RACE_STANDINGS")
end

function MenuFlow.on_gui_response(gui_id, response)
    -- 0a. Native GUI 1 Quit -> GUI 21 confirmation for custom frontends (bypasses ml.quit_race() visibox bug)
    if gui_id == 1 and MenuFlow.is_native_podium_quit_armed() then
        local quit_idx = MenuFlow.find_current_gui1_quit_button()
        if quit_idx ~= nil and response == quit_idx then
            App.native_podium_quit_pending       = true
            App.native_podium_quit_gui21_patched = false
            App.state                            = "RETURNING_TO_PODIUM"
            SettingsBackup.gui1_lock             = false
            SettingsBackup.standings_pause       = false
            SettingsBackup.standings_pause_pos   = nil
            SettingsBackup.standings_pause_color = nil
            SettingsBackup.set_standings_override(false)
            SettingsBackup.set_nav_sfx_muted(false)
            SettingsBackup.restore_cpu_cars()
            if ml.set_gui_yes_or_no_text then
                ml.set_gui_yes_or_no_text(0, Locale.t("podium_quit_caption"))
                ml.set_gui_yes_or_no_text(1, Locale.t("yes"))
                ml.set_gui_yes_or_no_text(2, Locale.t("no"))
            end
            UI.start_slide_out("POST_RACE_STANDINGS")
            return
        end
    end

    if gui_id == 21 and App.state == "RETURNING_TO_PODIUM" and App.native_podium_quit_pending then
        if response == 0 then
            App.native_podium_quit_pending       = false
            App.native_podium_quit_gui21_patched = false
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        else
            App.native_podium_quit_pending       = false
            App.native_podium_quit_gui21_patched = false
            App.state                            = "POST_RACE_FINAL"
            App.input_unlock_time                = (ml.time_now() or 0) + 0.35
            SettingsBackup.set_standings_pause(true)
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        end
        return
    end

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
                MenuFlow.enter_cup_selection(false, true)
            else
                -- Esc pressed: return to entry menu (GUI 2 in SP, GUI 20 in Split-Screen)
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                App.state            = "IDLE"
                App.menu_stack_dirty = true
                if App.is_single_player then
                    App.gui2_remember = true
                else
                    App.gui20_is_splitscreen = true
                    App.gui20_remember = true
                end
                ml.open_gui(App.get_entry_gui_id())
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

    -- 0. Ignore any synthetic responses from the Cup Summary camera pulse GUI or hidden Post-Race Pause GUI
    if (SettingsBackup.gui1_lock or SettingsBackup.standings_pause) and gui_id == 1 then
        return
    end
    if SettingsBackup.cup_cam_override and (gui_id == App.cup_cam_pulse_gui or gui_id == MenuFlow.CUP_SELECT_CAM_GUI_ID) then
        return
    end

    -- 1a. Track Split-Screen (GUI 19) vs Online Multiplayer (GUI 18) menu selections before GUI 20 opens
    if gui_id == 19 and response >= 0 then
        App.gui20_is_splitscreen = true
    elseif gui_id == 18 then
        App.gui20_is_splitscreen = false
    end

    -- 1b. GUI 20: Esc while Championship was highlighted under targeted gui20_override -> return to GUI 19
    if gui_id == 20 and response == -1 and SettingsBackup.gui20_override then
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        SettingsBackup.set_gui20_override(false)
        App.gui20_remember = false
        ml.open_gui(19)
        return
    end

    -- 1c. GUI 2: Esc while Custom Championship was highlighted under targeted gui2_override -> return to GUI 0
    if gui_id == 2 and response == -1 and SettingsBackup.gui2_override then
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        SettingsBackup.set_gui2_override(false)
        SettingsBackup.restore_gui2_patch()
        App.gui2_injected = false
        App.gui2_remember = false
        ml.open_gui(0)
        return
    end

    -- 2a. GUI 2: Single-Player Custom Championship button selected
    if gui_id == 2 and App.gui2_response_id >= 0 and response == App.gui2_response_id then
        if App.state == "SELECT_CUP" or App.state == "RESUME_PROMPT"
            or (App.state == "TRANSITIONING" and App.transition_target == "SELECT_CUP") then
            return
        end
        if not ensure_gui_utility() then
            ml.announce(Locale.t("missing_util"), 4.0)
            return
        end
        local from_override = SettingsBackup.gui2_override
        if from_override then
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        end
        SettingsBackup.restore_gui2_patch()
        App.gui2_injected = false
        MenuFlow.cancel_pending_transition()
        MenuFlow.cancel_prevmenu_repair()
        App.is_single_player = true
        App.player_count     = 1
        local saved = Persistence.load(true)
        if saved then
            SettingsBackup.set_gui2_override(false)
            App.pending_save      = saved
            App.state             = "RESUME_PROMPT"
            App.active_yesno_mode = "RESUME_SAVE"
            ml.start_gui_override()
            ml.set_gui_yes_or_no_text(0, Locale.t("resume_caption", saved.cup_name, saved.stage_index, #saved.stages))
            ml.set_gui_yes_or_no_text(1, Locale.t("resume_yes"))
            ml.set_gui_yes_or_no_text(2, Locale.t("resume_no"))
            ml.open_gui(21)
        else
            MenuFlow.enter_cup_selection(false, from_override)
        end
        return
    end

    -- 2b. GUI 20: Split-Screen Championship button selected (strictly disabled in Online Multiplayer)
    -- Match preserved gui20_response_id (or response >= 2 fallback, since native GUI 20 only has 0 and 1)
    if gui_id == 20 and MenuFlow.is_gui20_splitscreen()
        and ((App.gui20_response_id >= 0 and response == App.gui20_response_id) or (App.gui20_response_id < 0 and response >= 2)) then
        if App.state == "SELECT_CUP" or App.state == "RESUME_PROMPT"
            or (App.state == "TRANSITIONING" and App.transition_target == "SELECT_CUP") then
            return
        end
        if not ensure_gui_utility() then
            ml.announce(Locale.t("missing_util"), 4.0)
            return
        end
        local from_override = SettingsBackup.gui20_override
        if from_override then
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        end
        MenuFlow.cancel_pending_transition()
        MenuFlow.cancel_prevmenu_repair()
        App.is_single_player = false
        App.player_count     = clamp(ml.get_racing_player_count() or 2, 2, 4)
        local saved = Persistence.load(false)
        if saved then
            SettingsBackup.set_gui20_override(false)
            App.pending_save      = saved
            App.state             = "RESUME_PROMPT"
            App.active_yesno_mode = "RESUME_SAVE"
            ml.start_gui_override()
            ml.set_gui_yes_or_no_text(0, Locale.t("resume_caption", saved.cup_name, saved.stage_index, #saved.stages))
            ml.set_gui_yes_or_no_text(1, Locale.t("resume_yes"))
            ml.set_gui_yes_or_no_text(2, Locale.t("resume_no"))
            ml.open_gui(21)
        else
            MenuFlow.enter_cup_selection(false, from_override)
        end
        return
    end

    -- 3. GUI 3: Difficulty -> Esc back to unified Cup Selector; Accept marks glide to P1 GUI 4
    if gui_id == 3 and (App.state == "SELECT_DIFFICULTY" or (App.state == "TRANSITIONING" and App.transition_target == "SELECT_DIFFICULTY")) then
        if response == -1 then
            log_info("Returned from GUI 3 to unified SELECT_CUP")
            MenuFlow.enter_cup_selection(true, true)
            return
        elseif response >= 0 then
            App.difficulty_confirmed     = true
            App.setup_player_idx         = 1
            App.gui4_opened_from_lua     = false
            App.expecting_native_gui     = nil
            App.expecting_native_since   = nil
            App.expecting_recovery_sent  = false
            App.native_gui_missing_since = nil
            return
        end
    end

    -- 5. GUI 4: Player Name Entry -> player-index-aware Esc without interrupting native camera glides
    if gui_id == 4 and App.state == "SELECT_NAMES" then
        local rand_cars_live = App.random_cars_setup_active
            and (ml.is_random_cars_enabled and ml.is_random_cars_enabled() == true)
        if response == -1 then
            local now = ml.time_now() or 0
            local p = App.setup_player_idx or 1
            if (not App.is_single_player) and p > 1 then
                if rand_cars_live then
                    -- Random Cars skips GUI 5, so P2..P4 GUI 4 Esc returns natively to P(p-1) GUI 4
                    App.setup_player_idx         = p - 1
                    App.native_gui_entered_at    = now
                    App.native_gui_missing_since = nil
                    log_info(string.format("Split-screen (Random Cars) P%d GUI 4 Esc -> P%d GUI 4", p, App.setup_player_idx))
                else
                    -- Split-Screen Player 2..4: RVGL natively decrements CurrentPlayer and glides to previous player's GUI 5
                    App.setup_player_idx           = p - 1
                    App.state                      = "SELECT_CARS"
                    App.gui5_opened_from_lua       = false
                    App.cars_advancing_next_player = false
                    App.expecting_native_gui       = 5
                    App.expecting_native_since     = now
                    App.expecting_recovery_sent    = false
                    App.native_gui_seen_open       = false
                    App.native_gui_entered_at      = now
                    App.native_gui_missing_since   = nil
                    App.gui5_entered_at            = nil
                    App.gui5_locks_applied         = false
                    SettingsBackup.set_track_sfx_muted(true)
                    log_info(string.format("Split-screen P%d GUI 4 Esc -> expecting P%d GUI 5", p, App.setup_player_idx))
                end
            else
                -- Player 1 (SP or Split-Screen): MUST return to GUI 3 (Difficulty), never looping back into GUI 5
                App.setup_player_idx         = 1
                App.state                    = "SELECT_DIFFICULTY"
                App.difficulty_confirmed     = false
                App.expecting_native_gui     = 3
                App.expecting_native_since   = now
                App.expecting_recovery_sent  = false
                App.native_gui_seen_open     = false
                App.native_gui_entered_at    = now
                App.native_gui_missing_since = nil
                SettingsBackup.set_track_sfx_muted(false)
                log_info("P1 GUI 4 Esc -> expecting GUI 3 (Difficulty)")
            end
            return
        elseif response >= 0 then
            if rand_cars_live and (not App.is_single_player) and (App.setup_player_idx or 1) < (App.player_count or 1) then
                App.setup_player_idx = (App.setup_player_idx or 1) + 1
            end
            App.gui5_opened_from_lua       = false
            App.cars_advancing_next_player = false
            App.expecting_native_gui       = nil
            App.expecting_native_since     = nil
            App.expecting_recovery_sent    = false
            return
        end
    end

    -- 5b. GUI 5: Car Selection -> Esc returns to same player's GUI 4 (ignoring car search Esc)
    if gui_id == 5 and App.state == "SELECT_CARS" and response == -1 then
        local now = ml.time_now() or 0
        local csearch = ml.get_car_search and ml.get_car_search() or ""
        if csearch ~= "" or (App.car_search_active_until and now <= App.car_search_active_until) then
            App.car_search_active_until = nil
            return
        end
        SettingsBackup.restore_temp_player_car_locks()
        App.gui5_entered_at            = nil
        App.gui5_locks_applied         = false
        App.state                      = "SELECT_NAMES"
        App.cars_advancing_next_player = false
        App.expecting_native_gui       = 4
        App.expecting_native_since     = now
        App.expecting_recovery_sent    = false
        App.native_gui_seen_open       = false
        App.native_gui_entered_at      = now
        App.native_gui_missing_since   = nil
        SettingsBackup.set_track_sfx_muted(false)
        log_info(string.format("P%d GUI 5 Esc -> expecting P%d GUI 4 (from_lua=%s)",
            App.setup_player_idx or 1, App.setup_player_idx or 1, tostring(App.gui5_opened_from_lua)))
        return
    end

    -- 5b2. GUI 24: Car Confirm -> track advancing to next split-screen player vs cancelling back to GUI 5
    if gui_id == 24 and App.state == "SELECT_CARS" then
        if response == 0 then
            SettingsBackup.restore_temp_player_car_locks()
            App.gui5_entered_at    = nil
            App.gui5_locks_applied = false
            if (not App.is_single_player) and (App.setup_player_idx or 1) < (App.player_count or 1) then
                App.cars_advancing_next_player = true
            else
                App.cars_advancing_next_player = false
            end
        else
            App.cars_advancing_next_player = false
        end
        return
    end

    -- 5c. Repair corrupted RVGL PrevMenu chain (GUI 20 -> 19/18 -> 18 -> 2 -> 0) after returning to IDLE
    if App.state == "IDLE" and App.menu_stack_dirty and response == -1 then
        local back_map = {
            [20] = MenuFlow.is_gui20_splitscreen() and 19 or 18,
            [19] = 18,
            [18] = 2,
            [2]  = 0,
        }
        local target_gui = back_map[gui_id]
        if target_gui ~= nil then
            MenuFlow.cancel_prevmenu_repair()
            App.prevmenu_repair_timer_id = ml.set_timeout(60, function()
                App.prevmenu_repair_timer_id = nil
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

-- UI table is declared earlier so MenuFlow, Podium, and draw helpers share UI.xf & UI.anim

local function draw_centered_sprite_text(cx, y, text, r, g, b, a, scale)
    local safe = sprite_safe(text)
    local tw = measure_ui_text(safe, scale) or 0
    draw_ui_text(cx - tw / 2, y, safe, r, g, b, a or 255, scale)
end

local function draw_scrollbar(x, y, w, h, scroll_px, max_scroll_px, visible_ratio, tr, tg, tb)
    if max_scroll_px <= 0 then return end
    UI.rect(x, y, w, h, 24, 28, 42, 180)
    local thumb_h = math.max(28, math.floor(h * clamp(visible_ratio, 0.1, 1.0)))
    local frac = clamp(scroll_px / max_scroll_px, 0, 1)
    local thumb_y = y + math.floor((h - thumb_h) * frac)
    UI.rect(x, thumb_y, w, thumb_h, tr, tg, tb, 230)
end

function UI.play_track_switch_sfx()
    if ml.play_2d_sound_custom then
        local path = SFX.TV_STATIC_PATH
        if not ml.file_exists or ml.file_exists(path) then
            local sfx_vol = (ml.get_sfx_volume and ml.get_sfx_volume()) or 100
            if sfx_vol <= 0 then return end
            local vol = clamp((sfx_vol / 100.0) * (SFX.TV_STATIC_GAIN or 0.55), 0.0, 1.0)
            if ml.play_2d_sound_custom(path, vol, 1.0, 0.0) then
                return
            end
        end
    end
    ml.play_2d_sound(SFX.NAV, 100)
end

function UI.get_cup_default_cpus(cup)
    local pcount = math.max(1, tonumber(App.player_count) or 1)
    local min_cpu = App.get_min_cpu_count()
    local def_total = clamp((cup and cup.num_cars) or 8, pcount + min_cpu, MAX_TOTAL_CARS)
    return clamp(def_total - pcount, min_cpu, math.max(min_cpu, MAX_TOTAL_CARS - pcount))
end

function UI.format_tracks_count(n)
    local count = math.max(0, math.floor(tonumber(n) or 0))
    if count == 1 then
        return Locale.t("tracks_count_one", count)
    end
    local mod100 = count % 100
    local mod10  = count % 10
    if mod10 >= 2 and mod10 <= 4 and (mod100 < 12 or mod100 > 14) then
        return Locale.t("tracks_count_few", count)
    end
    return Locale.t("tracks_count_many", count)
end

function UI.get_cup_baseline(cup)
    if cup and cup.baseline then
        return cup.baseline
    end
    return {
        game_mode        = GameModes.resolve(cup and cup.game_mode, true) or GameModes.DEFAULT,
        cpu_count        = UI.get_cup_default_cpus(cup),
        laps_override    = 0,
        scheme_idx       = 1,
        pickups          = (cup == nil or cup.pickups ~= false),
        player_class_idx = 1,
        cpu_class_idx    = 1,
        allow_custom     = true,
        cpu_custom_skins = true,
    }
end

function UI.get_effective_cup_title()
    local cup = App.cup_data
    local base = (cup and (cup.base_name or cup.name)) or "Cup"
    if not cup then
        return base, base, nil
    end

    local tracks_modified = (cup.original_stages ~= nil)
        and (not CupParser.stages_equal(cup.stages, cup.original_stages))
    if tracks_modified then
        return base .. " (MOD)", base .. " {FF8855}(MOD){FFFFFF}", "MOD"
    end

    local b = UI.get_cup_baseline(cup)
    local rules_modified = ((App.opt_game_mode or GameModes.DEFAULT) ~= (b.game_mode or GameModes.DEFAULT))
        or (App.opt_cpu_count ~= b.cpu_count)
        or ((App.opt_laps_override or 0) ~= (b.laps_override or 0))
        or ((App.opt_scheme_idx or 1) ~= (b.scheme_idx or 1))
        or ((App.opt_pickups == true) ~= (b.pickups == true))
        or ((App.opt_player_class_idx or 1) ~= (b.player_class_idx or 1))
        or (cup.player_class_forced_cr == true)
        or ((App.opt_cpu_class_idx or 1) ~= (b.cpu_class_idx or 1))
        or ((App.opt_allow_custom == true) ~= (b.allow_custom == true))
        or ((App.opt_cpu_custom_skins == true) ~= (b.cpu_custom_skins == true))
    if rules_modified then
        return base .. " (CR)", base .. " {FFCC44}(CR){FFFFFF}", "CR"
    end

    return base, base, nil
end

function UI.get_prestart_layout(sw, sh)
    local screen_w = sw or 1920
    local screen_h = sh or 1080
    local cup = App.cup_data or { name = "Cup", base_name = "Cup", stages = {}, has_special_dir = false }

    local margin_x = math.max(50, (screen_w - 1480) / 2)
    local total_w  = math.min(1480, screen_w - margin_x * 2)
    local top_y    = 70
    local total_h  = screen_h - 140
    local frame_h  = total_h - 78
    local gap      = 28
    local left_w   = math.floor(total_w * 0.47)
    local right_w  = total_w - left_w - gap
    local left_x   = margin_x
    local right_x  = left_x + left_w + gap

    -- Left Panel vertical geometry (dynamic bottom-aligned Players block for 1-4 players)
    local lx           = left_x + 28
    local header_y     = top_y + 24
    local title_y      = header_y + 38
    local tracks_hdr_y = title_y + 42
    local list_top     = tracks_hdr_y + 32

    local pcount          = math.max(1, math.min(4, tonumber(App.player_count) or 1))
    local player_row_h    = 48
    local players_hdr_h   = 30
    local players_pad_bot = 16
    local players_block_h = players_hdr_h + (pcount * player_row_h) + players_pad_bot
    local py_hdr          = (top_y + frame_h) - players_block_h

    local missing_count   = CupParser.count_missing_stages(cup)
    local has_missing_note = (missing_count > 0)
    local has_dir_note     = (cup.has_special_dir == true)
    local note_lines       = (has_missing_note and 1 or 0) + (has_dir_note and 1 or 0)
    local note_h           = (note_lines == 2) and 46 or ((note_lines == 1) and 24 or 0)
    local list_bottom = py_hdr - note_h - 10
    local list_avail  = math.max(88, list_bottom - list_top)

    local track_row_h    = (UI.PRESTART_TRACK_CFG and UI.PRESTART_TRACK_CFG.row_h) or 68
    local show_add_row   = (App.prestart_mode == "LEFT_TRACKS"
        or App.prestart_mode == "TRACK_ACTION_MENU"
        or App.prestart_mode == "EDIT_MAP"
        or App.prestart_mode == "EDIT_LAPS"
        or App.prestart_mode == "MOVE_MAP")
    local stage_count    = #(cup.stages or {})
    local total_rows     = stage_count + (show_add_row and 1 or 0)
    local visible_rows   = math.max(1, math.floor(list_avail / track_row_h))
    local viewport_h     = visible_rows * track_row_h
    local max_scroll     = math.max(0, total_rows - visible_rows)

    return {
        sw               = screen_w,
        sh               = screen_h,
        margin_x         = margin_x,
        total_w          = total_w,
        top_y            = top_y,
        total_h          = total_h,
        frame_h          = frame_h,
        gap              = gap,
        left_w           = left_w,
        right_w          = right_w,
        left_x           = left_x,
        right_x          = right_x,
        lx               = lx,
        header_y         = header_y,
        title_y          = title_y,
        tracks_hdr_y     = tracks_hdr_y,
        list_top         = list_top,
        list_bottom      = list_bottom,
        viewport_h       = viewport_h,
        track_row_h      = track_row_h,
        show_add_row     = show_add_row,
        stage_count      = stage_count,
        total_rows       = total_rows,
        visible_rows     = visible_rows,
        max_scroll       = max_scroll,
        missing_count    = missing_count,
        has_missing_note = has_missing_note,
        has_dir_note     = has_dir_note,
        has_note         = (note_lines > 0),
        note_top_y       = py_hdr - note_h - 4,
        pcount           = pcount,
        py_hdr           = py_hdr,
        player_row_h     = player_row_h,
        players_hdr_h    = players_hdr_h,
    }
end

function UI.ensure_prestart_track_visible(target_idx)
    local sw, sh = ml.get_screen_size()
    local lay = UI.get_prestart_layout(sw, sh)
    local scroll = clamp(App.prestart_track_scroll or 0, 0, lay.max_scroll)
    if target_idx then
        local idx = clamp(target_idx, 1, math.max(1, lay.total_rows))
        if idx <= scroll then
            scroll = idx - 1
        elseif idx > scroll + lay.visible_rows then
            scroll = idx - lay.visible_rows
        end
        scroll = clamp(scroll, 0, lay.max_scroll)
    end
    App.prestart_track_scroll = scroll
    return lay
end

-- Fine-tuning parameters for Pre-Start Left Track List rows.
-- Note: draw_panel borders bleed outward by ~(16 * sel_thickness) px on every side.
UI.PRESTART_TRACK_CFG = {
    row_h         = 68,   -- Total height allocated per track row (px)
    row_gap       = 10,   -- Vertical gap between unselected track boxes (px)
    thumb_w       = 72,   -- Track preview thumbnail width (px, 1.5x of 48)
    thumb_h       = 48,   -- Track preview thumbnail height (px, 1.5x of 32)
    text_scale    = 0.75, -- Track name / order number font scale (~1.5x of 0.58)
    sub_scale     = 0.44, -- Track subtitle ("Difficulty | 333m") font scale below track name
    add_scale     = 0.70, -- "+ Add new track" label font scale
    num_col_w     = 62,   -- Width reserved for "14." order number before thumbnail (px)
    sel_thickness = 0.48, -- Selected row yellow panel border thickness (bleed ~7.7px)
    sel_inset_x   = 4,    -- Extra horizontal inset for selected panel so borders never clip
    sel_inset_y   = 11,   -- Extra vertical inset for selected panel so borders never overlap neighbors
}

-- Formats a compact "Difficulty | 333m" subtitle string for an installed track
function UI.format_track_meta(level_id, is_reversed)
    local meta = CupParser.get_level_meta(level_id, is_reversed == true)
    if not meta then return nil end
    local d = meta.difficulty
    local diff_key = "track_diff_unknown"
    if d == 1 then diff_key = "track_diff_easy"
    elseif d == 2 then diff_key = "track_diff_medium"
    elseif d == 3 then diff_key = "track_diff_hard"
    elseif d == 4 then diff_key = "track_diff_extreme" end
    local diff_lbl = Locale.t(diff_key)
    local len_m = (is_reversed == true and meta.len_reversed) or meta.len_normal
    local len_str = len_m and (tostring(len_m) .. "m") or "?m"
    return diff_lbl .. " | " .. len_str
end

-- Fine-tuning parameters for Pre-Start Row 8 (3 action buttons), Row 9 (START), & Footer bar.
-- Note: CustomGuiUtility draw_frame/draw_panel borders bleed outward by ~(16 * thickness) px on every side.
UI.PRESTART_BTN_CFG = {
    bar_side_inset   = 34,   -- Left/right inset inside the Right Panel frame (px)
    start_bottom_pad = 24,   -- Distance from bottom of Right Panel frame to START button (px)
    start_h          = 58,   -- START CHAMPIONSHIP button height (px)
    start_thickness  = 0.85, -- START CHAMPIONSHIP frame/panel border thickness
    start_text_scale = 0.80, -- START CHAMPIONSHIP font scale
    act_h            = 50,   -- Action buttons (Edit / Save / Reset) height (px)
    act_thickness    = 0.62, -- Action buttons border thickness (smaller = thinner border & less outward bleed)
    act_text_scale   = 0.50, -- Action buttons 2-line label font scale
    act_h_gap        = 28,   -- Horizontal gap between the 3 action buttons (needs >= 32 * act_thickness to avoid touching)
    act_v_gap             = 34,   -- Vertical gap between action buttons and START button (needs >= 16*(act+start thickness))
    footer_bottom_y       = 46,   -- Distance up from (top_y + total_h) to Footer bar top (smaller = lower down, more gap below main frames)
    show_cpu_pool_preview = true, -- Show compact "CPU Pool (N): ..." preview line above Points for all CPU Car Classes
}

function UI.format_car_pool_preview(names, prefix, max_w, scale)
    local pfx = sprite_safe(prefix or "")
    if not names or #names == 0 then return pfx .. "-" end
    local safe_names = {}
    for i = 1, #names do
        safe_names[i] = sprite_safe(tostring(names[i] or ""))
    end
    local full = pfx .. table.concat(safe_names, ", ")
    if not max_w or max_w <= 0 then
        return full
    end

    local sc = scale or 0.60
    local full_w = measure_ui_text(full, sc) or 0
    if full_w <= max_w then
        return full
    end

    local acc = pfx .. safe_names[1]
    local best = acc .. ", ..."
    if (measure_ui_text(best, sc) or 0) > max_w then
        return UI.truncate_ui_text(full, max_w, sc)
    end
    for i = 2, #safe_names - 1 do
        local next_acc = acc .. ", " .. safe_names[i]
        local candidate = next_acc .. ", ..."
        if (measure_ui_text(candidate, sc) or 0) <= max_w then
            acc = next_acc
            best = candidate
        else
            break
        end
    end
    return best
end

function UI.build_player_pool_preview(pcustom_cls, cup, max_w, scale)
    local pool = CustomCpuClasses.get_player_allowed_pool(App.opt_player_class_idx, cup)
    if pcustom_cls then
        local active_models = pcustom_cls.valid_models or {}
        local pfx = Locale.t("player_pool_preview", #active_models)
        if pfx ~= "" and pfx:sub(-1) ~= " " then
            pfx = pfx .. " "
        end
        local text
        if pcustom_cls.has_keywords and pcustom_cls.preview_entries then
            local kw_covered = pcustom_cls.kw_covered_all or {}
            local parts = {}
            for _, pe in ipairs(pcustom_cls.preview_entries) do
                if pe.kind == "keyword" then
                    if pe.stock_only then
                        parts[#parts + 1] = Locale.t("cpu_pool_stock_tag", pe.label)
                    else
                        parts[#parts + 1] = Locale.t("cpu_pool_class_one", pe.label)
                    end
                elseif pe.kind == "car" then
                    if not kw_covered[pe.mid] then
                        parts[#parts + 1] = pe.name
                    end
                end
            end
            text = UI.format_car_pool_preview(parts, pfx, max_w, scale)
        else
            text = UI.format_car_pool_preview(pcustom_cls.all_names or {}, pfx, max_w, scale)
        end
        if pcustom_cls.has_missing then
            return text, 255, 200, 130
        end
        return text, 165, 235, 195
    end

    local count
    local desc
    if pool.unrestricted then
        local catalog = ensure_car_catalog_scanned()
        count = catalog.total_models or 0
        desc  = Locale.t("cls_any_car")
    else
        count = #(pool.models or {})
        desc  = pool.range_summary or pool.label or "-"
    end
    local pfx = Locale.t("player_pool_preview", count)
    if pfx ~= "" and pfx:sub(-1) ~= " " then
        pfx = pfx .. " "
    end
    return UI.truncate_ui_text(pfx .. desc, max_w, scale), 165, 235, 195
end

function UI.build_cpu_pool_preview(custom_cls, cup, max_w, scale)
    local allow_custom = (App.opt_allow_custom == true)
    local eff_mode, eff_custom_cls, force_pool =
        CustomCpuClasses.resolve_effective_cpu_class(App.opt_cpu_class_idx, App.opt_player_class_idx)
    if force_pool then
        allow_custom = true
    end
    local active_custom = eff_custom_cls or custom_cls
    if active_custom then
        local active_models, active_names = CustomCpuClasses.get_active_pool(active_custom, allow_custom)
        local pfx = Locale.t("cpu_pool_preview", #active_models)
        if pfx ~= "" and pfx:sub(-1) ~= " " then
            pfx = pfx .. " "
        end
        local text
        if active_custom.has_keywords and active_custom.preview_entries then
            local eff_custom = (active_custom.all_custom or allow_custom)
            local kw_covered = eff_custom and (active_custom.kw_covered_all or {}) or (active_custom.kw_covered_stock or {})
            local parts = {}
            for _, pe in ipairs(active_custom.preview_entries) do
                if pe.kind == "keyword" then
                    if pe.stock_only then
                        parts[#parts + 1] = Locale.t("cpu_pool_stock_tag", pe.label)
                    elseif eff_custom or pe.has_stock then
                        parts[#parts + 1] = Locale.t("cpu_pool_class_one", pe.label)
                    end
                elseif pe.kind == "car" then
                    if (eff_custom or pe.is_stock) and not kw_covered[pe.mid] then
                        parts[#parts + 1] = pe.name
                    end
                end
            end
            text = UI.format_car_pool_preview(parts, pfx, max_w, scale)
        else
            text = UI.format_car_pool_preview(active_names, pfx, max_w, scale)
        end
        if active_custom.has_missing then
            return text, 255, 200, 130
        end
        return text, 165, 235, 195
    end

    local catalog = ensure_car_catalog_scanned()
    local counts = allow_custom and catalog.rating_counts_all or catalog.rating_counts_stock
    local class_mode = eff_mode or CPU_CLASS_MODES[App.opt_cpu_class_idx] or "CUP_CLASSES"

    local function summarize_ratings(raw_ratings)
        local seen = {}
        local uniq = {}
        for _, r in ipairs(raw_ratings) do
            if r ~= nil and not seen[r] then
                seen[r] = true
                uniq[#uniq + 1] = r
            end
        end
        table.sort(uniq)
        local total = 0
        local rnames = {}
        for _, r in ipairs(uniq) do
            total = total + (counts[r] or 0)
            rnames[#rnames + 1] = RATING_NAMES[r] or tostring(r)
        end
        local desc
        if #rnames == 0 then
            desc = "-"
        elseif #rnames == 1 then
            desc = Locale.t("cpu_pool_class_one", rnames[1])
        else
            desc = Locale.t("cpu_pool_class_many", table.concat(rnames, ", "))
        end
        return total, desc
    end

    local count = 0
    local desc = ""
    local forced_r = FORCED_CLASS_RATING[class_mode]
    if forced_r ~= nil then
        local eff_r = forced_r
        if eff_r == 5 and ((not allow_custom) or (not catalog.has_superpro_cpu)) then
            eff_r = 4
        end
        count, desc = summarize_ratings({ eff_r })
    elseif class_mode == "WILDCARD" then
        count = allow_custom and (catalog.total_cpu_all or 0) or (catalog.total_cpu_stock or 0)
        desc = Locale.t("cpu_pool_all_classes")
    elseif class_mode == "RATING_CLOCKWORK" then
        count = #catalog.clockwork_default + (allow_custom and #catalog.clockwork_custom or 0)
        if count == 0 then
            count = #catalog.clockwork_custom
        end
        desc = Locale.t("cpu_pool_class_one", Locale.t("cls_clockwork"))
    else
        local ratings = nil
        if class_mode == "CUP_CLASSES" and cup and cup.classes then
            local cup_r = {}
            for r = 1, 6 do
                if (cup.classes[r] or 0) > 0 then
                    cup_r[#cup_r + 1] = r - 1
                end
            end
            if #cup_r > 0 then
                ratings = cup_r
            end
        end
        if not ratings then
            -- MATCH_PLAYERS (or Cup Classes fallback when cup has no Classes)
            ratings = {}
            local pcount = math.max(1, tonumber(App.player_count) or 1)
            for p = 1, pcount do
                local hp = App.human_players and App.human_players[p]
                if hp and hp.model_id ~= nil then
                    local r = ml.get_car_model_rating(hp.model_id)
                    if r ~= nil then
                        ratings[#ratings + 1] = r
                    end
                end
            end
            if #ratings == 0 then
                ratings[1] = 0
            end
        end
        count, desc = summarize_ratings(ratings)
    end

    local pfx = Locale.t("cpu_pool_preview", count)
    if pfx ~= "" and pfx:sub(-1) ~= " " then
        pfx = pfx .. " "
    end
    local full = pfx .. desc
    return UI.truncate_ui_text(full, max_w, scale), 165, 235, 195
end

function UI.draw_shadowed_text(x, y, text, r, g, b, a, scale, with_shadow)
    if with_shadow then
        local plain = tostring(text or ""):gsub("{%x%x%x%x%x%x}", "")
        draw_ui_text(x + 2, y + 2, plain, 12, 14, 20, 180, scale)
        draw_ui_text(x + 1, y + 1, plain, 12, 14, 20, 105, scale)
    end
    draw_ui_text(x, y, text, r, g, b, a, scale)
end

function UI.draw_centered_shadowed_text(cx, y, text, r, g, b, a, scale, with_shadow)
    local safe = sprite_safe(text or "")
    local plain = safe:gsub("{%x%x%x%x%x%x}", "")
    local tw = measure_ui_text(plain, scale) or 0
    UI.draw_shadowed_text(cx - tw / 2, y, safe, r, g, b, a, scale, with_shadow)
end

-- Button scheme for Row 8 action buttons, START CHAMPIONSHIP, and Reset modal buttons:
-- Unselected = border only (draw_frame, transparent center); Selected = filled panel (draw_panel).
function UI.draw_action_button(x, y, w, h, line1, line2, selected, disabled, tr, tg, tb, scale_override, thickness_override)
    local thickness = thickness_override or ((h >= 58) and 0.85 or 0.65)
    if selected then
        if disabled then
            draw_panel(x, y, w, h, 155, 140, 72, 235, thickness)
        else
            draw_panel(x, y, w, h, 230, 194, 0, 255, thickness)
        end
    else
        if disabled then
            draw_frame(x, y, w, h, 120, 130, 155, 185, thickness)
        else
            draw_frame(x, y, w, h, tr, tg, tb, 235, thickness)
        end
    end

    local tx_r, tx_g, tx_b = 255, 255, 255
    if disabled then
        tx_r, tx_g, tx_b = selected and 235 or 155, selected and 235 or 165, selected and 235 or 188
    elseif not selected then
        tx_r, tx_g, tx_b = 235, 240, 255
    end

    local cx = x + w / 2
    if line2 and line2 ~= "" then
        local sc = scale_override or 0.54
        local max_text_w = math.max(40, w - 22)
        local s1 = UI.truncate_ui_text(line1, max_text_w, sc)
        local s2 = UI.truncate_ui_text(line2, max_text_w, sc)
        local _, th = measure_ui_text("Ag", sc)
        th = (th and th > 0) and th or math.floor(24 * sc)
        local line_gap = 4
        local block_h = th * 2 + line_gap
        local top_ty = y + math.floor((h - block_h) / 2)
        UI.draw_centered_shadowed_text(cx, top_ty, s1, tx_r, tx_g, tx_b, 255, sc, selected)
        UI.draw_centered_shadowed_text(cx, top_ty + th + line_gap, s2, tx_r, tx_g, tx_b, 255, sc, selected)
    else
        local sc = scale_override or 0.80
        local max_text_w = math.max(40, w - 28)
        local s1 = UI.truncate_ui_text(line1, max_text_w, sc)
        local _, th = measure_ui_text("Ag", sc)
        th = (th and th > 0) and th or math.floor(24 * sc)
        local ty = y + math.floor((h - th) / 2)
        UI.draw_centered_shadowed_text(cx, ty, s1, tx_r, tx_g, tx_b, 255, sc, selected)
    end
end

function UI.draw_prestart_track_action_modal(sw, sh, tr, tg, tb)
    local cup = App.cup_data
    local stages = cup and cup.stages or {}
    local idx = clamp(App.prestart_track_cursor or 1, 1, math.max(1, #stages))
    local st = stages[idx]
    if not st then return end

    local laps_locked = ((App.opt_laps_override or 0) > 0)
    local only_one    = (#stages <= 1)
    local st_missing  = CupParser.is_stage_missing(st)
    local at_cap      = (#stages >= MAX_CUP_STAGES)
    local dup_locked  = st_missing or at_cap
    local dup_note    = nil
    if st_missing then
        dup_note = Locale.t("act_locked_missing")
    elseif at_cap then
        dup_note = Locale.t("act_locked_max", MAX_CUP_STAGES)
    end

    local mw, mh = 540, 378
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 165)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 238)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    draw_centered_sprite_text(mx + mw / 2, my + 20, Locale.t("track_action_title", idx), 255, 215, 70, 255, 0.78)
    local dir_tag = UI.get_stage_dir_tag(st)
    local sub_plain
    if st_missing then
        sub_plain = (st.folder or st.name or "?") .. " " .. Locale.t("cup_stage_missing")
    else
        sub_plain = st.name .. (dir_tag and (" [" .. dir_tag .. "]") or "")
    end
    local fit_sub = UI.truncate_ui_text(sub_plain, mw - 56, 0.58)
    draw_centered_sprite_text(mx + mw / 2, my + 56, fit_sub, st_missing and 255 or 195, st_missing and 120 or 220, st_missing and 120 or 255, 255, 0.58)

    local opts = {
        { label = Locale.t("act_change_map"),    locked = false,       lock_note = nil },
        { label = Locale.t("act_change_laps"),   locked = laps_locked, lock_note = Locale.t("act_locked_laps") },
        { label = Locale.t("act_move_map"),      locked = only_one,    lock_note = Locale.t("act_locked_last") },
        { label = Locale.t("act_duplicate_map"), locked = dup_locked,  lock_note = dup_note },
        { label = Locale.t("act_remove_map"),    locked = only_one,    lock_note = Locale.t("act_locked_last") },
    }

    local row_y = my + 98
    local row_step = 52
    local row_h = 44
    local sc = 0.64
    local _, th = measure_ui_text("Ag", sc)
    th = (th and th > 0) and th or 16

    for i, opt in ipairs(opts) do
        local sel = (App.prestart_action_idx == i)
        if sel then
            if opt.locked then
                draw_panel(mx + 26, row_y, mw - 52, row_h, 130, 120, 75, 215, 0.75)
            else
                draw_panel(mx + 26, row_y, mw - 52, row_h, 230, 194, 0, 230, 0.75)
            end
        else
            ml.draw_rect(mx + 30, row_y + 2, mw - 60, row_h - 4, 26, 32, 48, 165)
        end

        local ty = row_y + math.floor((row_h - th) / 2)
        if opt.locked then
            local lr, lg, lb = sel and 225 or 135, sel and 225 or 142, sel and 225 or 160
            UI.draw_shadowed_text(mx + 44, ty, sprite_safe(opt.label), lr, lg, lb, 255, sc, sel)
            if opt.lock_note then
                local n_safe = sprite_safe(opt.lock_note)
                local nw = measure_ui_text(n_safe, 0.48) or 0
                UI.draw_shadowed_text(mx + mw - 42 - nw, ty + 3, n_safe, sel and 255 or 210, sel and 185 or 145, sel and 140 or 110, 255, 0.48, sel)
            end
        else
            local lr, lg, lb = sel and 255 or 210, sel and 255 or 225, sel and 255 or 245
            UI.draw_shadowed_text(mx + 44, ty, sprite_safe(opt.label), lr, lg, lb, 255, sc, sel)
        end
        row_y = row_y + row_step
    end
end

function UI.draw_prestart_edit_map_modal(sw, sh, tr, tg, tb)
    local ed = App.prestart_editor
    if not ed or not ed.all_catalog or #ed.all_catalog == 0 then return end
    local list       = ed.catalog or {}
    local search_txt = ed.search_text or ""
    local no_match   = (#list == 0)
    local entry      = (not no_match) and (list[ed.cat_idx] or list[1]) or nil
    local can_rev    = entry and CupParser.can_level_reverse(entry) or false

    local mw, mh = 660, 548
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 175)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 240)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    local title = ed.add_new and Locale.t("add_map_title") or Locale.t("edit_map_title")
    draw_centered_sprite_text(mx + mw / 2, my + 20, title, 255, 215, 70, 255, 0.82)

    -- Live track search bar (same styling & rules as Unified Cup Selector)
    local sbox_x = mx + 44
    local sbox_y = my + 58
    local sbox_w = mw - 88
    local sbox_h = 36
    local blink  = (math.floor((ml.time_now() or 0) * 2.4) % 2 == 0)
    local caret  = blink and "_" or ""

    if search_txt ~= "" and no_match then
        ml.draw_rect(sbox_x, sbox_y, sbox_w, sbox_h, 24, 26, 34, 200)
        draw_frame(sbox_x, sbox_y, sbox_w, sbox_h, 120, 125, 140, 200, 0.52)
    else
        ml.draw_rect(sbox_x, sbox_y, sbox_w, sbox_h, 18, 22, 36, 210)
        draw_frame(sbox_x, sbox_y, sbox_w, sbox_h, (search_txt ~= "") and 230 or tr, (search_txt ~= "") and 194 or tg, (search_txt ~= "") and 0 or tb, 210, 0.52)
    end

    local s_lbl = Locale.t("cup_search_label") .. ": "
    local s_sc  = 0.54
    local _, s_th = measure_ui_text("Ag", s_sc)
    s_th = (s_th and s_th > 0) and s_th or 14
    local s_ty  = sbox_y + math.floor((sbox_h - s_th) / 2)
    local lbl_w = measure_ui_text(sprite_safe(s_lbl), s_sc) or 56
    draw_ui_text(sbox_x + 12, s_ty, sprite_safe(s_lbl), 160, 195, 240, 255, s_sc)

    local max_val_w = math.max(60, sbox_w - 24 - lbl_w)
    if search_txt == "" then
        local ph = UI.truncate_ui_text(Locale.t("edit_map_search_placeholder"), max_val_w, s_sc)
        draw_ui_text(sbox_x + 12 + lbl_w, s_ty, ph, 120, 132, 158, 255, s_sc)
    elseif no_match then
        local fit_s = UI.truncate_ui_text(search_txt .. caret, max_val_w, s_sc)
        draw_ui_text(sbox_x + 12 + lbl_w, s_ty, fit_s, 142, 148, 165, 255, s_sc)
    else
        local fit_s = UI.truncate_ui_text(search_txt .. caret, max_val_w, s_sc)
        draw_ui_text(sbox_x + 12 + lbl_w, s_ty, fit_s, 255, 240, 145, 255, s_sc)
    end

    local thumb_w, thumb_h = 280, 186
    local thumb_x = mx + math.floor((mw - thumb_w) / 2)
    local thumb_y = my + 114

    if no_match then
        -- Unmatched filter state (same feedback as Cup Selector)
        draw_centered_sprite_text(mx + mw / 2, thumb_y + 72, Locale.t("edit_map_no_match"), 165, 172, 190, 255, 0.78)
        draw_centered_sprite_text(mx + mw / 2, thumb_y + 114, Locale.t("cup_search_no_match_sub"), 135, 155, 185, 255, 0.54)
    else
        local preview_stage = {
            level_id = entry.level_id,
            name     = entry.name,
            folder   = entry.folder,
            mirrored = (ed.mirrored == true),
            reversed = can_rev and (ed.reversed == true),
        }

        -- Large live track preview (affected by Mirrored/Reversed)
        UI.draw_track_gfx_thumb(preview_stage, thumb_x, thumb_y, thumb_w, thumb_h, 255)

        -- Left / Right browsing arrows around preview
        local ar, ag, ab = (#list > 1) and 255 or 115, (#list > 1) and 225 or 125, (#list > 1) and 95 or 145
        draw_centered_sprite_text(thumb_x - 36, thumb_y + math.floor(thumb_h / 2) - 14, "<", ar, ag, ab, 255, 1.05)
        draw_centered_sprite_text(thumb_x + thumb_w + 36, thumb_y + math.floor(thumb_h / 2) - 14, ">", ar, ag, ab, 255, 1.05)

        -- Track name + [M]/[R]/[MR] suffix + Sprint badge
        local dir_tag = UI.get_stage_dir_tag(preview_stage)
        local suffix_plain = dir_tag and (" [" .. dir_tag .. "]") or ""
        local sprint_plain = (entry.level_type == 4) and (" [" .. Locale.t("edit_map_sprint") .. "]") or ""
        local name_scale = 0.72
        local extra_w = measure_ui_text(sprite_safe(suffix_plain .. sprint_plain), name_scale) or 0
        local fit_name = UI.truncate_ui_text(entry.name, math.max(120, mw - 64 - extra_w), name_scale)
        local name_colored = fit_name
        if dir_tag then
            name_colored = name_colored .. " {FFBB55}[" .. dir_tag .. "]{FFFFFF}"
        end
        if entry.level_type == 4 then
            name_colored = name_colored .. " {66CCFF}[" .. Locale.t("edit_map_sprint") .. "]{FFFFFF}"
        end
        local full_plain_w = measure_ui_text(sprite_safe(fit_name .. suffix_plain .. sprint_plain), name_scale) or 0
        draw_ui_text(mx + math.floor((mw - full_plain_w) / 2), thumb_y + thumb_h + 16, sprite_safe(name_colored), 255, 255, 255, 255, name_scale)

        -- Track Difficulty | Length (updates live if Reversed is toggled)
        local track_meta = UI.format_track_meta(entry.level_id, preview_stage.reversed)
        if track_meta then
            draw_centered_sprite_text(mx + mw / 2, thumb_y + thumb_h + 46, track_meta, 152, 166, 192, 255, 0.65)
        end

        -- Catalog position counter
        local idx_str = string.format("<  %d / %d  >", ed.cat_idx, #list)
        draw_centered_sprite_text(mx + mw / 2, thumb_y + thumb_h + 80, idx_str, 165, 200, 245, 255, 0.56)
    end

    -- Mirrored (UP) & Reversed (DOWN) toggle cards
    local pill_w = 266
    local pill_h = 46
    local pill_y = my + mh - 106
    local pill1_x = mx + 44
    local pill2_x = mx + mw - 44 - pill_w

    local m_on = (ed.mirrored == true)
    local r_on = can_rev and (ed.reversed == true)
    if no_match then
        ml.draw_rect(pill1_x, pill_y, pill_w, pill_h, 22, 24, 34, 185)
        draw_frame(pill1_x, pill_y, pill_w, pill_h, 110, 115, 130, 165, 0.72)
        local m_txt = Locale.t("edit_map_mirror") .. ": " .. (m_on and Locale.t("val_on") or Locale.t("val_off"))
        draw_centered_sprite_text(pill1_x + pill_w / 2, pill_y + 13, m_txt, 140, 146, 162, 255, 0.56)

        ml.draw_rect(pill2_x, pill_y, pill_w, pill_h, 22, 24, 34, 185)
        draw_frame(pill2_x, pill_y, pill_w, pill_h, 110, 115, 130, 165, 0.72)
        local r_txt = Locale.t("edit_map_reverse") .. ": " .. (r_on and Locale.t("val_on") or Locale.t("val_off"))
        draw_centered_sprite_text(pill2_x + pill_w / 2, pill_y + 13, r_txt, 140, 146, 162, 255, 0.56)
    else
        ml.draw_rect(pill1_x, pill_y, pill_w, pill_h, m_on and 70 or 26, m_on and 58 or 32, m_on and 24 or 48, 205)
        draw_frame(pill1_x, pill_y, pill_w, pill_h, m_on and 230 or tr, m_on and 194 or tg, m_on and 0 or tb, 235, 0.72)
        local m_txt = Locale.t("edit_map_mirror") .. ": " .. (m_on and ("{FFCC44}" .. Locale.t("val_on") .. "{FFFFFF}") or ("{99A8C2}" .. Locale.t("val_off") .. "{FFFFFF}"))
        draw_centered_sprite_text(pill1_x + pill_w / 2, pill_y + 13, m_txt, 255, 255, 255, 255, 0.56)

        if can_rev then
            ml.draw_rect(pill2_x, pill_y, pill_w, pill_h, r_on and 70 or 26, r_on and 58 or 32, r_on and 24 or 48, 205)
            draw_frame(pill2_x, pill_y, pill_w, pill_h, r_on and 230 or tr, r_on and 194 or tg, r_on and 0 or tb, 235, 0.72)
            local r_txt = Locale.t("edit_map_reverse") .. ": " .. (r_on and ("{FFCC44}" .. Locale.t("val_on") .. "{FFFFFF}") or ("{99A8C2}" .. Locale.t("val_off") .. "{FFFFFF}"))
            draw_centered_sprite_text(pill2_x + pill_w / 2, pill_y + 13, r_txt, 255, 255, 255, 255, 0.56)
        else
            ml.draw_rect(pill2_x, pill_y, pill_w, pill_h, 22, 24, 34, 185)
            draw_frame(pill2_x, pill_y, pill_w, pill_h, 110, 115, 130, 165, 0.72)
            local r_txt = Locale.t("edit_map_reverse") .. ": {CC7766}" .. Locale.t("val_na") .. "{FFFFFF}"
            draw_centered_sprite_text(pill2_x + pill_w / 2, pill_y + 13, r_txt, 155, 160, 175, 255, 0.56)
        end
    end

    -- Bottom randomize hint (auto-switches TAB / Y via Locale.t based on last input device)
    local rh_r, rh_g, rh_b = (#list > 1) and 185 or 125, (#list > 1) and 210 or 135, (#list > 1) and 245 or 155
    draw_centered_sprite_text(mx + mw / 2, my + mh - 42, Locale.t("edit_map_random_hint"), rh_r, rh_g, rh_b, 255, 0.52)
end

function UI.draw_prestart_edit_laps_modal(sw, sh, tr, tg, tb)
    local ed = App.prestart_editor
    if not ed then return end

    local mw, mh = 500, 246
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 175)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 240)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    draw_centered_sprite_text(mx + mw / 2, my + 22, Locale.t("edit_laps_title"), 255, 215, 70, 255, 0.80)
    local fit_name = UI.truncate_ui_text(ed.stage_name or "", mw - 56, 0.60)
    draw_centered_sprite_text(mx + mw / 2, my + 60, fit_name, 195, 220, 255, 255, 0.60)

    local box_w, box_h = 260, 66
    local box_x = mx + math.floor((mw - box_w) / 2)
    local box_y = my + 104
    draw_panel(box_x, box_y, box_w, box_h, 230, 194, 0, 225, 0.85)
    UI.draw_centered_shadowed_text(mx + mw / 2, box_y + 18, string.format("<  %d  >", ed.laps or 3), 255, 255, 255, 255, 0.96, true)

    draw_centered_sprite_text(mx + mw / 2, my + mh - 46, Locale.t("edit_laps_step"), 185, 210, 245, 255, 0.52)
end

function UI.draw_prestart_confirm_reset_modal(sw, sh, tr, tg, tb)
    local mw, mh = 680, 252
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 180)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 242)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    draw_centered_sprite_text(mx + mw / 2, my + 24, Locale.t("reset_title"), 255, 215, 70, 255, 0.80)

    -- Word-wrap message across 1 or 2 centered lines if needed
    local msg = Locale.ts("reset_confirm_msg")
    local msg_sc = 0.60
    local max_msg_w = mw - 64
    local mw_px = measure_ui_text(msg, msg_sc) or 0
    if mw_px <= max_msg_w then
        draw_centered_sprite_text(mx + mw / 2, my + 86, msg, 240, 245, 255, 255, msg_sc)
    else
        local line1, line2 = "", ""
        for word in msg:gmatch("%S+") do
            local cand = (line1 == "") and word or (line1 .. " " .. word)
            if line2 == "" and (measure_ui_text(cand, msg_sc) or 0) <= max_msg_w then
                line1 = cand
            else
                line2 = (line2 == "") and word or (line2 .. " " .. word)
            end
        end
        draw_centered_sprite_text(mx + mw / 2, my + 74, line1, 240, 245, 255, 255, msg_sc)
        draw_centered_sprite_text(mx + mw / 2, my + 104, line2, 240, 245, 255, 255, msg_sc)
    end

    local btn_w, btn_h = 200, 56
    local btn_gap = 40
    local total_bw = btn_w * 2 + btn_gap
    local bx1 = mx + math.floor((mw - total_bw) / 2)
    local bx2 = bx1 + btn_w + btn_gap
    local by  = my + mh - 86

    UI.draw_action_button(bx1, by, btn_w, btn_h, Locale.t("yes"), nil, (App.prestart_reset_choice == 1), false, tr, tg, tb, 0.72)
    UI.draw_action_button(bx2, by, btn_w, btn_h, Locale.t("no"),  nil, (App.prestart_reset_choice == 2), false, tr, tg, tb, 0.72)
end

-- Helper: draws 1-3 wrapped centered lines inside max_w (used by modals and hints)
function UI.draw_wrapped_centered(cx, top_y, text, max_w, scale, r, g, b, line_step)
    local safe = sprite_safe(text or "")
    local step = line_step or math.floor(26 * scale + 10)
    if (measure_ui_text(safe, scale) or 0) <= max_w then
        draw_centered_sprite_text(cx, top_y, safe, r, g, b, 255, scale)
        return 1
    end
    local lines = {}
    local cur = ""
    for word in safe:gmatch("%S+") do
        local cand = (cur == "") and word or (cur .. " " .. word)
        if cur ~= "" and (measure_ui_text(cand, scale) or 0) > max_w then
            lines[#lines + 1] = cur
            cur = word
        else
            cur = cand
        end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    for i = 1, math.min(#lines, 3) do
        draw_centered_sprite_text(cx, top_y + (i - 1) * step, lines[i], r, g, b, 255, scale)
    end
    return math.min(#lines, 3)
end

-- ====================================================================================================
-- UNIFIED CHAMPIONSHIP CUP SELECTOR UI (All | Original Cups | Mod Custom Cups)
-- ====================================================================================================

function UI.draw_unified_cup_selector(dt)
    if not ensure_gui_utility() then return end
    local sw, sh = ml.get_screen_size()
    local ox, oy, alpha, visible = UI.step_anim(dt, "SELECT_CUP", sw, sh)
    if not visible then return end
    UI.begin_xf(ox, oy, alpha)

    local tr, tg, tb = get_theme_rgb()

    local win_w   = math.min(1340, sw - 96)
    local win_x   = math.floor((sw - win_w) / 2)
    local top_y   = 58
    local total_h = sh - 130
    local frame_h = total_h - 82

    UI.rect(win_x - 8, top_y - 8, win_w + 16, frame_h + 16, 14, 16, 26, 224)
    draw_frame(win_x, top_y, win_w, frame_h, tr, tg, tb, 255, 1.0)

    draw_centered_sprite_text(sw / 2, top_y + 18, Locale.t("cup_sel_title"), 255, 215, 70, 255, 0.90)

    -- Top toolbar: Source filter pills (left) + Live search box (right)
    local bar_y = top_y + 62
    local bar_h = 40
    local list  = App.cup_filtered_list or {}
    local search_txt = App.cup_search_text or ""
    local no_match   = (#list == 0)

    local cnt_all  = #(App.cup_all_list or {})
    local cnt_orig = App.cup_count_game or 0
    local cnt_mod  = App.cup_count_mod or 0
    local cur_f    = App.cup_source_filter or "all"

    local tabs = {
        { id = "all",        lbl = string.format("%s (%d)", Locale.t("cup_filter_all"),        cnt_all),  rgb = { 230, 194,   0 } },
        { id = "original",   lbl = string.format("%s (%d)", Locale.t("cup_filter_original"),   cnt_orig), rgb = {  90, 185, 245 } },
        { id = "mod_custom", lbl = string.format("%s (%d)", Locale.t("cup_filter_mod_custom"), cnt_mod),  rgb = {  90, 220, 130 } },
    }
    local tab_x = win_x + 36
    local tab_sc = 0.50
    local _, tab_th = measure_ui_text("Ag", tab_sc)
    tab_th = (tab_th and tab_th > 0) and tab_th or 13
    for _, t in ipairs(tabs) do
        local tw = (measure_ui_text(sprite_safe(t.lbl), tab_sc) or 80) + 26
        local active = (cur_f == t.id)
        if active then
            UI.rect(tab_x, bar_y + 2, tw, bar_h - 4, t.rgb[1], t.rgb[2], t.rgb[3], 65)
            draw_frame(tab_x, bar_y + 2, tw, bar_h - 4, t.rgb[1], t.rgb[2], t.rgb[3], 240, 0.52)
            draw_centered_sprite_text(tab_x + tw / 2, bar_y + math.floor((bar_h - tab_th) / 2), t.lbl, 255, 255, 255, 255, tab_sc)
        else
            UI.rect(tab_x, bar_y + 2, tw, bar_h - 4, 24, 28, 42, 160)
            draw_centered_sprite_text(tab_x + tw / 2, bar_y + math.floor((bar_h - tab_th) / 2), t.lbl, 150, 165, 192, 255, tab_sc)
        end
        tab_x = tab_x + tw + 12
    end

    -- Search box on the right side of the top toolbar
    local sbox_x = math.max(tab_x + 16, win_x + win_w - 410)
    local sbox_w = math.max(160, (win_x + win_w - 36) - sbox_x)
    local blink  = (math.floor((ml.time_now() or 0) * 2.4) % 2 == 0)
    local caret  = blink and "_" or ""

    if search_txt ~= "" and no_match then
        UI.rect(sbox_x, bar_y + 2, sbox_w, bar_h - 4, 24, 26, 34, 200)
        draw_frame(sbox_x, bar_y + 2, sbox_w, bar_h - 4, 120, 125, 140, 200, 0.52)
    else
        UI.rect(sbox_x, bar_y + 2, sbox_w, bar_h - 4, 18, 22, 36, 210)
        draw_frame(sbox_x, bar_y + 2, sbox_w, bar_h - 4, (search_txt ~= "") and 230 or tr, (search_txt ~= "") and 194 or tg, (search_txt ~= "") and 0 or tb, 210, 0.52)
    end

    local s_lbl = Locale.t("cup_search_label") .. ": "
    local s_sc  = 0.54
    local _, s_th = measure_ui_text("Ag", s_sc)
    s_th = (s_th and s_th > 0) and s_th or 14
    local s_ty = bar_y + math.floor((bar_h - s_th) / 2)
    local lbl_w = measure_ui_text(sprite_safe(s_lbl), s_sc) or 56
    draw_ui_text(sbox_x + 12, s_ty, sprite_safe(s_lbl), 160, 195, 240, 255, s_sc)

    local max_val_w = math.max(60, sbox_w - 24 - lbl_w)
    if search_txt == "" then
        local ph = UI.truncate_ui_text(Locale.t("cup_search_placeholder"), max_val_w, s_sc)
        draw_ui_text(sbox_x + 12 + lbl_w, s_ty, ph, 120, 132, 158, 255, s_sc)
    elseif no_match then
        local fit_s = UI.truncate_ui_text(search_txt .. caret, max_val_w, s_sc)
        draw_ui_text(sbox_x + 12 + lbl_w, s_ty, fit_s, 142, 148, 165, 255, s_sc)
    else
        local fit_s = UI.truncate_ui_text(search_txt .. caret, max_val_w, s_sc)
        draw_ui_text(sbox_x + 12 + lbl_w, s_ty, fit_s, 255, 240, 145, 255, s_sc)
    end

    -- Body: Empty / No-Match state OR Selected Cup Carousel + 3-Line Metadata + Track Preview
    if #list == 0 then
        local mid_y = top_y + math.floor(frame_h / 2) - 16
        if search_txt ~= "" then
            draw_centered_sprite_text(sw / 2, mid_y, Locale.t("cup_search_no_match"), 165, 172, 190, 255, 0.84)
            draw_centered_sprite_text(sw / 2, mid_y + 44, Locale.t("cup_search_no_match_sub"), 135, 155, 185, 255, 0.58)
        elseif cur_f == "mod_custom" then
            draw_centered_sprite_text(sw / 2, mid_y, Locale.t("mod_cups_empty1"), 235, 240, 255, 255, 0.80)
            draw_centered_sprite_text(sw / 2, mid_y + 44, Locale.t("mod_cups_empty2"), 170, 205, 245, 255, 0.58)
        else
            draw_centered_sprite_text(sw / 2, mid_y, Locale.t("cup_search_no_match"), 235, 240, 255, 255, 0.80)
        end
    else
        local idx = clamp(App.cup_sel_idx or 1, 1, #list)
        App.cup_sel_idx = idx
        local cup = list[idx]

        -- Format-based title badge (Gold: Vanilla [STOCK], Blue: all .txt [Custom], Green: all .modcup [Mod])
        local badge_lbl, cat_hex
        if cup.catalog == "stock" then
            badge_lbl = Locale.t("cup_badge_stock")
            cat_hex   = "{FFD740}"
        elseif cup.catalog == "mod_custom" or cup.is_modcup then
            badge_lbl = Locale.t("cup_badge_mod_custom")
            cat_hex   = "{66EE88}"
        else
            badge_lbl = Locale.t("cup_badge_game")
            cat_hex   = "{66CCFF}"
        end

        -- Cup carousel bar (< Cup Name (idx/total) [BADGE] [STATUS] >)
        local car_y = top_y + 126
        local car_w = win_w - 72
        local car_x = win_x + 36
        draw_panel(car_x, car_y, car_w, 56, 230, 194, 0, 225, 0.70)
        UI.draw_shadowed_text(car_x + 22, car_y + 13, "<", 255, 255, 255, 255, 0.92, true)
        local r_arr_w = measure_ui_text(">", 0.92) or 18
        UI.draw_shadowed_text(car_x + car_w - 22 - r_arr_w, car_y + 13, ">", 255, 255, 255, 255, 0.92, true)

        local idx_tag     = string.format(" (%d/%d)", idx, #list)
        local cat_plain   = " [" .. badge_lbl .. "]"
        local cat_col     = " " .. cat_hex .. "[" .. badge_lbl .. "]{FFFFFF}"
        local err_plain   = ""
        local err_col     = ""
        if cup.parse_error then
            local pe_lbl = Locale.t("cup_badge_parse_error")
            err_plain = " [" .. pe_lbl .. "]"
            err_col   = " {FF5555}[" .. pe_lbl .. "]{FFFFFF}"
        elseif not cup.valid then
            local ms_lbl = Locale.t("mod_cups_missing_badge")
            err_plain = " [" .. ms_lbl .. "]"
            err_col   = " {FF5555}[" .. ms_lbl .. "]{FFFFFF}"
        end
        local cname_sc    = 0.80
        local extra_w     = measure_ui_text(sprite_safe(idx_tag .. cat_plain .. err_plain), cname_sc) or 0
        local fit_cname   = UI.truncate_ui_text(cup.name or cup.folder, math.max(120, car_w - 110 - extra_w), cname_sc)
        local full_w      = measure_ui_text(sprite_safe(fit_cname .. idx_tag .. cat_plain .. err_plain), cname_sc) or 0
        UI.draw_shadowed_text(car_x + math.floor((car_w - full_w) / 2), car_y + 15,
            sprite_safe(fit_cname .. "{FFF0AA}" .. idx_tag .. "{FFFFFF}" .. cat_col .. err_col),
            255, 255, 255, 255, cname_sc, true)

        -- 3-Line Metadata Strip:
        --   Line 1: Complete file path relative to RVGL GameDir (Gold=Vanilla, Blue=cups/, Green=mods/)
        --   Line 2: Difficulty | Cars | Tracks
        --   Line 3: Points preview
        local path_disp
        if cup.source_path and cup.source_path ~= "" then
            path_disp = cup.source_path
        else
            local fname = (cup.folder and cup.folder ~= "") and cup.folder or "cup"
            if not fname:match("%.[Tt][Xx][Tt]$") and not fname:match("%.[Mm][Oo][Dd][Cc][Uu][Pp]$") then
                fname = fname .. (cup.is_modcup and ".modcup" or ".txt")
            end
            path_disp = "cups/" .. fname
        end
        -- Folder-based path color: Gold=Vanilla stock, Blue=cups/, Green=mods/...
        local path_hex
        if cup.catalog == "stock" then
            path_hex = "{FFD740}"
        elseif string.lower(path_disp):sub(1, 5) == "cups/" then
            path_hex = "{66CCFF}"
        else
            path_hex = "{66EE88}"
        end
        local path_sc = 0.56
        local path_fit = UI.truncate_colored_text(path_hex .. path_disp .. "{FFFFFF}", win_w - 72, path_sc)
        local path_plain = path_fit:gsub("{%x%x%x%x%x%x}", "")
        local path_w = measure_ui_text(path_plain, path_sc) or 0
        draw_ui_text(math.floor(sw / 2 - path_w / 2), top_y + 196, path_fit, 255, 255, 255, 255, path_sc)

        local list_top = top_y + 320
        if cup.parse_error then
            local mid_y = list_top + math.max(20, math.floor(((top_y + frame_h - 20) - list_top) / 2) - 48)
            local err_msg = Locale.t("cup_parse_error_line", tonumber(cup.parse_error.line) or 1)
            draw_centered_sprite_text(sw / 2, mid_y, err_msg, 255, 95, 95, 255, 0.80)
            if cup.parse_error.reason and cup.parse_error.reason ~= "" then
                UI.draw_wrapped_centered(sw / 2, mid_y + 42, cup.parse_error.reason, win_w - 120, 0.58, 240, 200, 190, 24)
            end
            draw_centered_sprite_text(sw / 2, mid_y + 92, Locale.t("cup_parse_error_hint"), 170, 195, 230, 255, 0.54)
        else
            local diff_opt = CupParser.DIFFICULTY_OPTIONS[(cup.cup_difficulty or 0) + 1] or CupParser.DIFFICULTY_OPTIONS[1]
            local diff_lbl = Locale.t(diff_opt.key)
            local meta_line = string.format("%s: %s   |   %s: %d   |   %s",
                Locale.t("mod_cups_meta_diff"), diff_lbl,
                Locale.t("mod_cups_meta_cars"), tonumber(cup.num_cars) or 8,
                UI.format_tracks_count(#(cup.stages or {})))
            local meta_fit = UI.truncate_ui_text(meta_line, win_w - 80, 0.56)
            draw_centered_sprite_text(sw / 2, top_y + 224, meta_fit, 195, 222, 255, 255, 0.56)

            local pts_preview = format_points_preview(cup.points, "Points: ", win_w - 100, 0.54)
            draw_centered_sprite_text(sw / 2, top_y + 252, pts_preview, 155, 200, 245, 255, 0.54)

            -- Line 4: Dedicated Player Car restriction row directly above track preview
            local p_eval = CustomCpuClasses.evaluate_cup_player_class(cup)
            local pc_sc = 0.54
            local pc_prefix = Locale.t("cup_meta_player_cars") .. ": "
            local pc_val_hex = p_eval.restricted and "{FFD740}" or "{A8C4E8}"
            local pc_badge = ""
            if p_eval.status == "all_missing" then
                pc_badge = " {FF5555}" .. Locale.t("cup_player_no_cars_badge") .. "{FFFFFF}"
            elseif p_eval.status == "partial_missing" then
                pc_badge = " {FF5555}" .. Locale.t("cls_missing_cars") .. "{FFFFFF}"
            end
            local pc_colored = "{9BC4EE}" .. pc_prefix .. pc_val_hex .. (p_eval.label or Locale.t("cls_any_car")) .. "{FFFFFF}" .. pc_badge
            local pc_fit = UI.truncate_colored_text(pc_colored, win_w - 90, pc_sc)
            local pc_plain = pc_fit:gsub("{%x%x%x%x%x%x}", "")
            local pc_w = measure_ui_text(pc_plain, pc_sc) or 0
            draw_ui_text(math.floor(sw / 2 - pc_w / 2), top_y + 282, pc_fit, 255, 255, 255, 255, pc_sc)

            -- Scrollable track preview list (Up/Down) — shows missing tracks in-order with raw name + big (MISSING)
            local stages     = cup.stages or {}
            local row_h      = 56
            local vis_rows   = CupParser.get_mod_cup_visible_rows(sh)
            local viewport_h = vis_rows * row_h
            local max_scroll = math.max(0, #stages - vis_rows)
            App.cup_track_scroll = clamp(App.cup_track_scroll or 0, 0, max_scroll)

            local has_sb  = (max_scroll > 0)
            local row_x   = win_x + 40
            local row_w   = win_w - 80 - (has_sb and 16 or 0)
            local thumb_w, thumb_h = 64, 42
            local name_sc = 0.74
            local sub_sc  = (UI.PRESTART_TRACK_CFG and UI.PRESTART_TRACK_CFG.sub_scale) or 0.44
            local _, name_th = measure_ui_text("Ag", name_sc)
            name_th = (name_th and name_th > 0) and name_th or 18
            local _, sub_th = measure_ui_text("Ag", sub_sc)
            sub_th = (sub_th and sub_th > 0) and sub_th or 11
            local sub_gap = 4

            if UI.set_clip(win_x + 24, list_top, win_w - 48, viewport_h) then
                local first_row = App.cup_track_scroll + 1
                local last_row  = math.min(#stages, App.cup_track_scroll + vis_rows)
                for r = first_row, last_row do
                    local st = stages[r]
                    local ry = list_top + (r - first_row) * row_h
                    local is_missing = (st and st.missing == true)

                    if is_missing then
                        UI.rect(row_x, ry + 3, row_w, row_h - 6, 58, 22, 28, 178)
                    elseif r % 2 == 0 then
                        UI.rect(row_x, ry + 3, row_w, row_h - 6, 24, 30, 46, 155)
                    else
                        UI.rect(row_x, ry + 3, row_w, row_h - 6, 32, 38, 56, 155)
                    end

                    local ty = ry + math.floor((row_h - name_th) / 2)
                    draw_ui_text(row_x + 12, ty, string.format("%2d.", r), is_missing and 255 or 185, is_missing and 140 or 205, is_missing and 140 or 235, 255, name_sc)

                    local tx = row_x + 62
                    local thumb_y = ry + math.floor((row_h - thumb_h) / 2)
                    if is_missing then
                        UI.rect(tx - 2, thumb_y - 2, thumb_w + 4, thumb_h + 4, 195, 65, 65, 210)
                        UI.rect(tx, thumb_y, thumb_w, thumb_h, 34, 14, 18, 255)
                        draw_centered_sprite_text(tx + thumb_w / 2, thumb_y + math.floor((thumb_h - 18) / 2), "?", 255, 110, 110, 255, 0.72)

                        local text_x = tx + thumb_w + 16
                        local raw_name = st.folder or st.name or "?"
                        local miss_tag = Locale.t("cup_stage_missing")
                        local miss_sc  = 0.84
                        local miss_w   = (measure_ui_text(sprite_safe("  " .. miss_tag), miss_sc) or 110)
                        local fit_raw  = UI.truncate_ui_text(raw_name, math.max(80, (row_x + row_w - 16) - text_x - miss_w), name_sc)
                        local raw_w    = measure_ui_text(fit_raw, name_sc) or 0
                        draw_ui_text(text_x, ty, fit_raw, 235, 195, 195, 255, name_sc)
                        local _, m_th = measure_ui_text("Ag", miss_sc)
                        m_th = (m_th and m_th > 0) and m_th or 20
                        draw_ui_text(text_x + raw_w + 14, ry + math.floor((row_h - m_th) / 2), sprite_safe(miss_tag), 255, 78, 78, 255, miss_sc)
                    else
                        UI.draw_track_gfx_thumb(st, tx, thumb_y, thumb_w, thumb_h, 255)
                        local dir_tag     = UI.get_stage_dir_tag(st)
                        local dir_plain   = dir_tag and (" [" .. dir_tag .. "]") or ""
                        local dir_colored = dir_tag and (" {FFBB55}[" .. dir_tag .. "]{FFFFFF}") or ""
                        local laps_txt    = " (" .. Locale.t("laps_short", st.laps or 3) .. ")"
                        local text_x      = tx + thumb_w + 16
                        local suf_w       = measure_ui_text(sprite_safe(dir_plain .. laps_txt), name_sc) or 0
                        local max_line_w  = math.max(80, (row_x + row_w - 14) - text_x)
                        local fit_tn      = UI.truncate_ui_text(st.name or st.folder or "", math.max(80, max_line_w - suf_w), name_sc)
                        local track_meta  = UI.format_track_meta(st.level_id, st.reversed == true)
                        if track_meta then
                            local block_top = ry + math.floor((row_h - (name_th + sub_gap + sub_th)) / 2)
                            draw_ui_text(text_x, block_top, sprite_safe(fit_tn .. dir_colored .. "{96C8FF}" .. laps_txt .. "{FFFFFF}"), 245, 245, 245, 255, name_sc)
                            local fit_meta = UI.truncate_ui_text(track_meta, max_line_w, sub_sc)
                            draw_ui_text(text_x, block_top + name_th + sub_gap, fit_meta, 152, 166, 192, 255, sub_sc)
                        else
                            draw_ui_text(text_x, ty, sprite_safe(fit_tn .. dir_colored .. "{96C8FF}" .. laps_txt .. "{FFFFFF}"), 245, 245, 245, 255, name_sc)
                        end
                    end
                end
                UI.clear_clip()
            end

            if has_sb then
                local sb_x = win_x + win_w - 42
                draw_scrollbar(sb_x, list_top + 2, 8, viewport_h - 4, App.cup_track_scroll, max_scroll, vis_rows / math.max(1, #stages), tr, tg, tb)
            end
        end
    end

    -- Corrupt .modcup error popup modal (if user pressed Enter/A on an unparseable file)
    if App.cup_parse_error_modal then
        local em = App.cup_parse_error_modal
        local mw, mh = 760, 260
        local mx = math.floor((sw - mw) / 2)
        local my = math.floor((sh - mh) / 2)
        ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 185)
        ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 18, 16, 24, 246)
        draw_frame(mx, my, mw, mh, 210, 65, 65, 255, 1.0)
        draw_centered_sprite_text(mx + mw / 2, my + 24, Locale.t("cup_parse_error_line", tonumber(em.line) or 1), 255, 105, 95, 255, 0.78)
        local fit_f = UI.truncate_ui_text(em.file or "", mw - 64, 0.54)
        draw_centered_sprite_text(mx + mw / 2, my + 74, fit_f, 160, 230, 175, 255, 0.54)
        if em.reason and em.reason ~= "" then
            UI.draw_wrapped_centered(mx + mw / 2, my + 114, em.reason, mw - 64, 0.58, 240, 220, 215, 24)
        end
        draw_centered_sprite_text(mx + mw / 2, my + mh - 42, Locale.t("cup_parse_error_close"), 185, 215, 255, 255, 0.56)
    end

    -- Missing Player Car Class cars modal (Corner Cases 4a & 4b, shown before Difficulty & Car Selection)
    if App.cup_missing_cars_modal then
        local mm = App.cup_missing_cars_modal
        local mw = math.min(860, sw - 80)
        local paragraphs = {}
        for para in (tostring(mm.msg or "") .. "\n"):gmatch("(.-)\n") do
            if trim(para) ~= "" then
                paragraphs[#paragraphs + 1] = trim(para)
            end
        end
        local est_lines = math.max(3, #paragraphs * 2)
        local mh = clamp(150 + est_lines * 28, 250, sh - 160)
        local mx = math.floor((sw - mw) / 2)
        local my = math.floor((sh - mh) / 2)
        local is_none = (mm.kind == "none")
        local fr, fg, fb = is_none and 215 or 230, is_none and 70 or 165, is_none and 68 or 45
        local tr_t, tg_t, tb_t = is_none and 255 or 255, is_none and 110 or 210, is_none and 95 or 85

        ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 192)
        ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 18, 16, 26, 248)
        draw_frame(mx, my, mw, mh, fr, fg, fb, 255, 1.0)
        draw_centered_sprite_text(mx + mw / 2, my + 24, mm.title or "", tr_t, tg_t, tb_t, 255, 0.80)

        local py = my + 78
        local max_py = my + mh - 64
        for idx_p, para in ipairs(paragraphs) do
            if py >= max_py then break end
            local pr, pg, pb = 240, 242, 252
            if idx_p == #paragraphs then
                pr, pg, pb = 255, 155, 140
            end
            local used = UI.draw_wrapped_centered(mx + mw / 2, py, para, mw - 72, 0.56, pr, pg, pb, 25)
            py = py + used * 25 + 10
        end

        draw_centered_sprite_text(mx + mw / 2, my + mh - 40, Locale.t("cup_missing_cars_hint"), 185, 215, 255, 255, 0.56)
    end

    -- Delete Cup modal (Yes/No confirmation, cannot-delete notice, or deleted confirmation)
    if App.cup_delete_modal then
        local dm = App.cup_delete_modal
        local mw = math.min(820, sw - 80)
        local mh = (dm.kind == "confirm") and 292 or ((dm.file and dm.file ~= "") and 272 or 224)
        local mx = math.floor((sw - mw) / 2)
        local my = math.floor((sh - mh) / 2)
        ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 188)
        ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 246)
        local fr, fg, fb = tr, tg, tb
        local tr_t, tg_t, tb_t = 255, 205, 75
        if dm.kind == "cannot" then
            fr, fg, fb = 210, 75, 70
            tr_t, tg_t, tb_t = 255, 115, 95
        elseif dm.kind == "done" then
            fr, fg, fb = 85, 205, 120
            tr_t, tg_t, tb_t = 120, 245, 155
        end
        draw_frame(mx, my, mw, mh, fr, fg, fb, 255, 1.0)

        draw_centered_sprite_text(mx + mw / 2, my + 24, dm.title or "", tr_t, tg_t, tb_t, 255, 0.82)
        local used_lines = UI.draw_wrapped_centered(mx + mw / 2, my + 74, dm.msg or "", mw - 68, 0.58, 240, 245, 255, 26)
        if dm.file and dm.file ~= "" then
            local file_y = my + 74 + (used_lines * 26) + 12
            local fcol_r, fcol_g, fcol_b = 110, 238, 145
            if string.lower(dm.file):sub(1, 5) == "cups/" then
                fcol_r, fcol_g, fcol_b = 110, 205, 255
            end
            local fit_f = UI.truncate_ui_text(dm.file, mw - 64, 0.54)
            draw_centered_sprite_text(mx + mw / 2, file_y, fit_f, fcol_r, fcol_g, fcol_b, 255, 0.54)
        end

        if dm.kind == "confirm" then
            local btn_w, btn_h = 200, 54
            local btn_gap = 40
            local total_bw = btn_w * 2 + btn_gap
            local bx1 = mx + math.floor((mw - total_bw) / 2)
            local bx2 = bx1 + btn_w + btn_gap
            local by  = my + mh - 82
            UI.draw_action_button(bx1, by, btn_w, btn_h, Locale.t("yes"), nil, (dm.choice == 1), false, tr, tg, tb, 0.72)
            UI.draw_action_button(bx2, by, btn_w, btn_h, Locale.t("no"),  nil, (dm.choice == 2), false, tr, tg, tb, 0.72)
        else
            draw_centered_sprite_text(mx + mw / 2, my + mh - 42, Locale.t("cup_del_ok_hint"), 185, 215, 255, 255, 0.56)
        end
    end

    -- Bottom helper bar (cleanly separated below main frame)
    local bcfg   = UI.PRESTART_BTN_CFG
    local foot_y = top_y + total_h - (bcfg.footer_bottom_y or 44)
    UI.rect(win_x - 8, foot_y - 6, win_w + 16, 52, 14, 16, 26, 205)
    draw_frame(win_x, foot_y, win_w, 40, tr, tg, tb, 235, 0.7)
    local h_key
    if App.cup_parse_error_modal then
        h_key = "cup_parse_error_close"
    elseif App.cup_missing_cars_modal then
        h_key = "cup_missing_cars_hint"
    elseif App.cup_delete_modal then
        h_key = (App.cup_delete_modal.kind == "confirm") and "cup_del_confirm_hint" or "cup_del_ok_hint"
    else
        h_key = (search_txt ~= "") and "cup_sel_hint_clear" or "cup_sel_hint"
    end
    local fit_hint = UI.truncate_ui_text(Locale.t(h_key), win_w - 32, 0.55)
    draw_centered_sprite_text(sw / 2, foot_y + 9, fit_hint, 200, 220, 255, 255, 0.55)
    UI.end_xf()
end

-- ====================================================================================================
-- CUP SAVING VALIDATION & PRE-SAVE MODALS
-- ====================================================================================================

-- Pre-Start 'Save Cup settings to the file' button gate:
-- Only blocked if no stages, unresolved missing tracks, or no (CR)/(MOD) modification.
-- All Original RVGL format limits are checked inside SAVE_CUP_FORM when 'Original revolt cup' is selected.
function UI.get_save_cup_block_reasons()
    local reasons = {}
    local cup = App.cup_data
    local stages = (cup and cup.stages) or {}
    local missing_count, missing_names = CupParser.count_missing_stages(cup)

    if #stages == 0 then
        reasons[#reasons + 1] = Locale.t("save_blocked_no_stages")
    end

    if missing_count > 0 then
        reasons[#reasons + 1] = Locale.t("save_blocked_missing_tracks", missing_count)
        if #missing_names > 0 then
            reasons[#reasons + 1] = Locale.t("blocked_missing_list", CupParser.format_missing_names(missing_names, 6))
        end
    else
        local _, _, suffix_kind = UI.get_effective_cup_title()
        if not suffix_kind then
            reasons[#reasons + 1] = Locale.t("save_blocked_no_changes")
        end
    end

    return reasons
end

-- Checks Original RVGL .txt compatibility for SAVE_CUP_FORM (used to highlight red items & gate Original save)
function UI.get_original_cup_compat()
    local cup = App.cup_data
    local stages = (cup and cup.stages) or {}
    local pcount = math.max(1, tonumber(App.player_count) or 1)
    local total_cars = pcount + (App.opt_cpu_count or 0)
    local class_mode = CustomCpuClasses.get_mode_id(App.opt_cpu_class_idx)

    local pclass_mode = CustomCpuClasses.get_player_mode_id(App.opt_player_class_idx)

    local res = {
        gamemode_bad     = false,
        tracks_bad       = false,
        cars_bad         = false,
        class_bad        = false,
        player_class_bad = false,
        reasons          = {},
    }

    if not GameModes.supports_original_txt(App.opt_game_mode) then
        res.gamemode_bad = true
        res.reasons[#res.reasons + 1] = Locale.t("save_blocked_gamemode", tostring(App.opt_game_mode or GameModes.DEFAULT))
    end

    if #stages == 0 then
        res.tracks_bad = true
        res.reasons[#res.reasons + 1] = Locale.t("save_blocked_no_stages")
    elseif #stages > CupParser.MAX_ORIGINAL_STAGES then
        res.tracks_bad = true
        res.reasons[#res.reasons + 1] = Locale.t("save_blocked_tracks_max", CupParser.MAX_ORIGINAL_STAGES, #stages)
    end

    if total_cars < 4 or total_cars > MAX_NATIVE_CARS then
        res.cars_bad = true
        res.reasons[#res.reasons + 1] = Locale.t("save_blocked_cars_range", total_cars)
    end

    if pclass_mode ~= "ANY_CAR" then
        res.player_class_bad = true
        local pcls_label = CustomCpuClasses.get_player_display_name(App.opt_player_class_idx)
        res.reasons[#res.reasons + 1] = Locale.t("save_blocked_player_class", pcls_label)
    end

    if not CupParser.EXPORTABLE_CLASS_MODES[class_mode] then
        res.class_bad = true
        local cls_label = CustomCpuClasses.get_display_name(App.opt_cpu_class_idx)
        res.reasons[#res.reasons + 1] = Locale.t("save_blocked_class", cls_label)
    elseif class_mode == "MATCH_PLAYERS" or (class_mode == "CUP_CLASSES" and (not cup or not cup.classes)) then
        local any_std = false
        for _, hp in ipairs(App.human_players or {}) do
            local r = ml.get_car_model_rating and ml.get_car_model_rating(hp.model_id) or nil
            if r and r >= 0 and r <= 5 then
                any_std = true
                break
            end
        end
        if not any_std then
            res.class_bad = true
            res.reasons[#res.reasons + 1] = Locale.t("save_blocked_player_rating")
        end
    end

    return res
end

function UI.get_start_cup_block_reasons()
    local reasons = {}
    local cup = App.cup_data
    local stages = (cup and cup.stages) or {}

    if #stages == 0 then
        reasons[#reasons + 1] = Locale.t("start_blocked_no_stages")
        return reasons
    end

    local missing_count, missing_names = CupParser.count_missing_stages(cup)
    if missing_count > 0 then
        reasons[#reasons + 1] = Locale.t("start_blocked_missing", missing_count)
        if #missing_names > 0 then
            reasons[#reasons + 1] = Locale.t("blocked_missing_list", CupParser.format_missing_names(missing_names, 6))
        end
    end

    local cars_ok, mismatched, p_pool = CustomCpuClasses.validate_human_players(App.human_players, App.opt_player_class_idx, cup)
    if not cars_ok and #mismatched > 0 then
        reasons[#reasons + 1] = Locale.t("start_blocked_player_cars_hdr")
        local is_ss = (tonumber(App.player_count) or 1) >= 2
        for _, m in ipairs(mismatched) do
            if is_ss then
                reasons[#reasons + 1] = "  " .. Locale.t("start_blocked_player_entry_ss", m.player_id, m.name, m.car_name)
            else
                reasons[#reasons + 1] = "  " .. Locale.t("start_blocked_player_entry_sp", m.name, m.car_name)
            end
        end
        reasons[#reasons + 1] = Locale.t("start_blocked_allowed_cars", p_pool.range_summary or p_pool.label or "")
        reasons[#reasons + 1] = Locale.t("start_blocked_player_fix_hint")
    end

    return reasons
end

function UI.get_save_form_lock_error(form)
    if not form then return Locale.t("save_err_empty_name") end
    local cname = trim(form.cup_name or "")
    local fname = trim(form.file_name or "")
    if cname == "" then
        return Locale.t("save_err_empty_name")
    end
    if fname == "" then
        return Locale.t("save_err_empty_file")
    end
    if CupParser.is_vanilla_name(cname) then
        return Locale.t("save_err_vanilla_name")
    end
    if CupParser.is_vanilla_filename(fname) then
        return Locale.t("save_err_vanilla_file")
    end
    if form.save_type == "original" then
        local compat = UI.get_original_cup_compat()
        if #compat.reasons > 0 then
            return compat.reasons[1]
        end
    end
    return nil
end

function UI.draw_prestart_save_blocked_modal(sw, sh, tr, tg, tb, title_key)
    local reasons = App.prestart_save_block_reasons or UI.get_save_cup_block_reasons()
    local mw = math.min(820, sw - 80)
    local per_item = (#reasons > 4) and 38 or 52
    local mh = 172 + (#reasons * per_item)
    mh = clamp(mh, 230, sh - 120)
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 180)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 244)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    draw_centered_sprite_text(mx + mw / 2, my + 24, Locale.t(title_key or "save_blocked_title"), 255, 130, 95, 255, 0.84)

    local ry = my + 74
    local max_ry = my + mh - 56
    local gap_y = (#reasons > 4) and 8 or 14
    for _, msg in ipairs(reasons) do
        if ry >= max_ry then break end
        local is_sub = (type(msg) == "string" and msg:sub(1, 2) == "  ")
        local disp = is_sub and trim(msg) or ("- " .. tostring(msg))
        local cr, cg, cb = is_sub and 255 or 240, is_sub and 145 or 235, is_sub and 130 or 225
        local used = UI.draw_wrapped_centered(mx + mw / 2, ry, disp, mw - 72, 0.56, cr, cg, cb, 23)
        ry = ry + used * 23 + gap_y
    end

    draw_centered_sprite_text(mx + mw / 2, my + mh - 42, Locale.t("save_blocked_hint"), 185, 215, 255, 255, 0.56)
end

-- Overhauled single-column SAVE CUP TO FILE modal:
--   Top: Championship Rules Summary (incompatible rules in RED when Original revolt cup is selected)
--   Row 1: Save Type toggle ('Original revolt cup' vs 'Mod custom cup save')
--   Rows 2-4: Cup Name, Cup File Name [.txt/.modcup], Cup Difficulty
--   Rows 5-8: Cup Unlock Conditions, Retry Attempts, Qualify Position, Cup Completion Position (UnlockPos)
--   Row 9: Save Cup to the file button
--   Below modal: context-sensitive description / red validation error box
function UI.draw_prestart_save_cup_modal(sw, sh, tr, tg, tb)
    local form = App.prestart_save_form
    if not form then return end

    local is_orig = (form.save_type == "original")
    local compat  = UI.get_original_cup_compat()
    local compact = (sh < 860)

    local mw              = math.min(940, sw - 64)
    local sum_hdr_h       = compact and 18 or 23
    local sum_row_h       = compact and 17 or 22
    local sum_box_h       = sum_hdr_h + (sum_row_h * 5) + (compact and 8 or 10)
    local sum_to_rows_gap = compact and 12 or 16
    local row_step        = compact and 38 or 49
    local box_h           = compact and 26 or 34
    local sel_h           = box_h
    local sel_thick       = compact and 0.50 or 0.60
    local btn_gap         = compact and 8 or 12
    local btn_h           = compact and 38 or 48
    local btn_thick       = compact and 0.64 or 0.72
    local bottom_pad      = compact and 16 or 24
    local desc_h          = compact and 46 or 62
    local desc_gap        = compact and 24 or 32
    local title_h         = compact and 38 or 52

    local mh = title_h + sum_box_h + sum_to_rows_gap + (row_step * 8) + btn_gap + btn_h + bottom_pad
    local total_stack = mh + desc_gap + desc_h
    local mx = math.floor((sw - mw) / 2)
    local my = math.max(10, math.floor((sh - (compact and 88 or 84) - total_stack) / 2))

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 188)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 246)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    draw_centered_sprite_text(mx + mw / 2, my + (compact and 12 or 18), Locale.t("save_form_title"), 255, 215, 70, 255, compact and 0.74 or 0.84)

    -- 1. CHAMPIONSHIP RULES SUMMARY (2-column x 4-row grid)
    local cup        = App.cup_data
    local stages     = (cup and cup.stages) or {}
    local pcount     = math.max(1, tonumber(App.player_count) or 1)
    local total_cars = pcount + (App.opt_cpu_count or 0)
    local scheme     = App.point_schemes[App.opt_scheme_idx] or App.point_schemes[1]
    local _, _, pool_forced = CustomCpuClasses.resolve_effective_cpu_class(App.opt_cpu_class_idx, App.opt_player_class_idx)

    local sum_x = mx + 26
    local sum_y = my + title_h
    local sum_w = mw - 52
    ml.draw_rect(sum_x, sum_y, sum_w, sum_box_h, 20, 24, 38, 215)
    draw_frame(sum_x, sum_y, sum_w, sum_box_h, tr, tg, tb, 175, 0.45)

    local sh_sc = compact and 0.48 or 0.54
    draw_centered_sprite_text(mx + mw / 2, sum_y + (compact and 4 or 6), Locale.t("save_summary_header"), 255, 215, 95, 255, sh_sc)

    local sum_left = {
        { lbl = Locale.t("save_summary_tracks"), val = UI.format_tracks_count(#stages), bad = is_orig and compat.tracks_bad, ignored = false },
        { lbl = Locale.t("opt_laps"),            val = ((App.opt_laps_override or 0) == 0) and Locale.t("val_per_stage") or Locale.t("laps_forced_fmt", App.opt_laps_override), bad = false, ignored = false },
        { lbl = Locale.t("opt_pickups"),         val = App.opt_pickups and Locale.t("val_on") or Locale.t("val_off"), bad = false, ignored = is_orig },
        { lbl = Locale.t("opt_cpu_pool"),        val = pool_forced and Locale.t("pool_custom_forced") or (App.opt_allow_custom and Locale.t("pool_custom") or Locale.t("pool_stock")), bad = false, ignored = is_orig },
        { lbl = Locale.t("opt_player_class"),    val = CustomCpuClasses.get_player_display_name(App.opt_player_class_idx), bad = is_orig and compat.player_class_bad, ignored = is_orig and (not compat.player_class_bad) },
    }
    local sum_right = {
        { lbl = Locale.t("opt_cpus"),      val = Locale.t("cars_total_fmt", total_cars, App.opt_cpu_count or 0), bad = is_orig and compat.cars_bad, ignored = false },
        { lbl = Locale.t("opt_points"),    val = (scheme and scheme.name) or Locale.t("scheme_cup"), bad = false, ignored = false },
        { lbl = Locale.t("opt_cpu_class"), val = CustomCpuClasses.get_display_name(App.opt_cpu_class_idx), bad = is_orig and compat.class_bad, ignored = false },
        { lbl = Locale.t("opt_cpu_skins"), val = App.opt_cpu_custom_skins and Locale.t("skins_custom") or Locale.t("skins_stock"), bad = false, ignored = is_orig },
        nil,
    }

    local sum_sc = compact and 0.46 or 0.52
    local col_w  = math.floor((sum_w - 36) / 2)
    local lx_col = sum_x + 14
    local rx_col = lx_col + col_w + 12
    local sy_row = sum_y + sum_hdr_h + (compact and 3 or 5)
    for r_i = 1, 5 do
        local function draw_sum_cell(cx, cell_w, item)
            if not item then return end
            local lbl_s = sprite_safe(item.lbl .. ": ")
            local lw = measure_ui_text(lbl_s, sum_sc) or 90
            local lr, lg, lb, vr, vg, vb
            if item.bad then
                lr, lg, lb = 255, 100, 100
                vr, vg, vb = 255,  78,  78
            elseif item.ignored then
                lr, lg, lb = 105, 112, 128
                vr, vg, vb = 115, 122, 138
            else
                lr, lg, lb = 165, 190, 225
                vr, vg, vb = 235, 240, 255
            end
            draw_ui_text(cx, sy_row, lbl_s, lr, lg, lb, 255, sum_sc)
            local fit_v = UI.truncate_ui_text(item.val or "", math.max(50, cell_w - lw - 4), sum_sc)
            draw_ui_text(cx + lw, sy_row, fit_v, vr, vg, vb, 255, sum_sc)
        end
        if r_i == 5 then
            draw_sum_cell(lx_col, sum_w - 28, sum_left[5])
        else
            draw_sum_cell(lx_col, col_w, sum_left[r_i])
            draw_sum_cell(rx_col, col_w, sum_right[r_i])
        end
        sy_row = sy_row + sum_row_h
    end

    -- 2. FORM ROWS (1 Save Type, 2-4 Cup Info, 5-8 Progression/Qualification — all enabled for both formats)
    local max_qualify = is_orig and math.min(3, total_cars) or clamp(total_cars, 1, MAX_TOTAL_CARS)
    local max_unlock  = is_orig and math.min(3, total_cars) or clamp(total_cars, 1, MAX_TOTAL_CARS)
    local blink = (math.floor((ml.time_now() or 0) * 2.4) % 2 == 0)
    local caret = blink and "_" or " "

    local diff_opt = CupParser.DIFFICULTY_OPTIONS[(form.difficulty or 0) + 1] or CupParser.DIFFICULTY_OPTIONS[1]
    local diff_str = string.format("%d: %s", diff_opt.id, Locale.t(diff_opt.key))

    local obt_opt = CupParser.OBTAIN_OPTIONS[1]
    for _, o in ipairs(CupParser.OBTAIN_OPTIONS) do
        if o.id == form.obtain then obt_opt = o; break end
    end
    local obt_str = string.format("%d: %s", obt_opt.id, Locale.t(obt_opt.key))

    local tries_val
    if is_orig then
        tries_val = (form.num_tries ~= nil and form.num_tries >= 0) and clamp(form.num_tries, 0, 100) or 3
    else
        tries_val = (form.num_tries ~= nil) and clamp(form.num_tries, -1, 100) or -1
    end
    local tries_str  = (tries_val < 0) and Locale.t("save_val_tries_inf") or tostring(tries_val)

    local qual_val   = clamp(form.qualify_pos or max_qualify, 1, max_qualify)
    local qual_str   = (qual_val >= total_cars)
        and Locale.t("save_val_pos_any", qual_val)
        or tostring(qual_val)

    local unlock_val = clamp(form.unlock_pos or max_unlock, 1, max_unlock)
    local unlock_str = (unlock_val >= total_cars)
        and Locale.t("save_val_pos_any", unlock_val)
        or tostring(unlock_val)

    local file_ext = is_orig and ".txt" or ".modcup"
    local type_lbl = is_orig and Locale.t("save_type_original") or Locale.t("save_type_mod_custom")

    local rows = {
        { label = Locale.t("save_fld_type"),       kind = "select", val = "< " .. type_lbl .. " >",                disabled = false, is_type = true },
        { label = Locale.t("save_fld_name"),       kind = "text",   val = form.cup_name or "",  suffix = "",       disabled = false },
        { label = Locale.t("save_fld_filename"),   kind = "text",   val = form.file_name or "", suffix = file_ext, disabled = false },
        { label = Locale.t("save_fld_difficulty"), kind = "select", val = "< " .. diff_str .. " >",                disabled = false },
        { label = Locale.t("save_fld_obtain"),     kind = "select", val = "< " .. obt_str .. " >",                 disabled = false, muted = not is_orig },
        { label = Locale.t("save_fld_tries"),      kind = "select", val = "< " .. tries_str .. " >",               disabled = false, muted = not is_orig },
        { label = Locale.t("save_fld_qualify"),    kind = "select", val = "< " .. qual_str .. " >",                disabled = false, muted = not is_orig },
        { label = Locale.t("save_fld_unlock"),     kind = "select", val = "< " .. unlock_str .. " >",              disabled = false },
    }

    local row_y = sum_y + sum_box_h + sum_to_rows_gap
    local sc    = compact and 0.50 or 0.58
    local _, th = measure_ui_text("Ag", sc)
    th = (th and th > 0) and th or 15

    for i, r in ipairs(rows) do
        local sel = (form.cursor == i) and (not r.disabled)
        if sel then
            draw_panel(mx + 26, row_y, mw - 52, sel_h, 230, 194, 0, 220, sel_thick)
        elseif r.disabled then
            ml.draw_rect(mx + 30, row_y, mw - 60, box_h, 20, 23, 34, 130)
        else
            ml.draw_rect(mx + 30, row_y, mw - 60, box_h, 28, 34, 52, 165)
        end
        local ty = row_y + math.floor((box_h - th) / 2)
        local lr, lg, lb
        if r.disabled then
            lr, lg, lb = 105, 112, 128
        elseif r.muted then
            lr, lg, lb = sel and 185 or 122, sel and 190 or 128, sel and 202 or 144
        else
            lr, lg, lb = sel and 255 or 195, sel and 255 or 215, sel and 255 or 240
        end
        UI.draw_shadowed_text(mx + 44, ty, sprite_safe(r.label), lr, lg, lb, 255, sc, sel)

        if r.kind == "text" then
            local box_w = math.min(460, math.floor(mw * 0.52))
            local bx = mx + mw - 44 - box_w
            ml.draw_rect(bx, row_y + 3, box_w, box_h - 6, sel and 18 or 16, sel and 22 or 20, sel and 36 or 32, 225)
            local raw_txt = r.val .. (sel and caret or "")
            local suf_w = (r.suffix ~= "") and (measure_ui_text(r.suffix, sc) or 0) or 0
            local fit_v = UI.truncate_ui_text(raw_txt, box_w - 22 - suf_w, sc)
            local suf_col = is_orig and "{66CCFF}" or "{66EE88}"
            local disp = fit_v .. ((r.suffix ~= "") and (suf_col .. r.suffix .. "{FFFFFF}") or "")
            draw_ui_text(bx + 10, ty, sprite_safe(disp), 255, 245, 165, 255, sc)
        else
            local val_safe = sprite_safe(r.val)
            local vw = measure_ui_text(val_safe, sc) or 0
            local vr, vg, vb
            if r.disabled then
                vr, vg, vb = 105, 112, 128
            elseif r.muted then
                vr, vg, vb = sel and 185 or 122, sel and 190 or 128, sel and 202 or 144
            elseif r.is_type then
                if is_orig then
                    vr, vg, vb = 105, 205, 255
                else
                    vr, vg, vb = 110, 240, 145
                end
            else
                vr, vg, vb = 255, sel and 250 or 240, sel and 190 or 140
            end
            UI.draw_shadowed_text(mx + mw - 44 - vw, ty, val_safe, vr, vg, vb, 255, sc, sel)
        end
        row_y = row_y + row_step
    end

    -- 3. ROW 9: SAVE CUP TO THE FILE BUTTON
    local form_err = UI.get_save_form_lock_error(form)
    local btn_w = mw - 120
    local btn_x = mx + 60
    local btn_y = row_y + btn_gap
    UI.draw_action_button(btn_x, btn_y, btn_w, btn_h, Locale.t("save_btn_commit"), nil,
        (form.cursor == 9), (form_err ~= nil), tr, tg, tb, compact and 0.62 or 0.70, btn_thick)

    -- 4. DESCRIPTION / VALIDATION HINT BOX DIRECTLY BELOW MODAL
    local desc_y = my + mh + desc_gap
    ml.draw_rect(mx - 8, desc_y - 6, mw + 16, desc_h + 12, 14, 16, 26, 228)
    draw_frame(mx, desc_y, mw, desc_h, tr, tg, tb, 235, 0.70)

    local desc_txt
    local dr, dg, db = 200, 225, 255
    if form.cursor == 9 and form_err then
        desc_txt = form_err
        dr, dg, db = 255, 125, 95
    elseif form.cursor == 1 then
        desc_txt = Locale.t(is_orig and "save_desc_type_original" or "save_desc_type_mod_custom")
    elseif form.cursor == 2 then
        desc_txt = Locale.t("save_desc_name")
    elseif form.cursor == 3 then
        desc_txt = Locale.t(is_orig and "save_desc_filename_orig" or "save_desc_filename_mod")
    elseif form.cursor == 4 then
        desc_txt = Locale.t("save_desc_difficulty")
    elseif form.cursor == 5 then
        desc_txt = Locale.t(is_orig and "save_desc_obtain" or "save_desc_obtain_mod")
    elseif form.cursor == 6 then
        desc_txt = Locale.t(is_orig and "save_desc_tries" or "save_desc_tries_mod")
    elseif form.cursor == 7 then
        desc_txt = Locale.t(is_orig and "save_desc_qualify" or "save_desc_qualify_mod", max_qualify)
    elseif form.cursor == 8 then
        desc_txt = Locale.t("save_desc_unlock", max_unlock)
    else
        desc_txt = Locale.t(is_orig and "save_desc_commit_orig" or "save_desc_commit_mod")
    end
    UI.draw_wrapped_centered(mx + mw / 2, desc_y + (compact and 7 or 10), desc_txt, mw - 52, compact and 0.48 or 0.54, dr, dg, db, compact and 18 or 22)
end

function UI.draw_prestart_save_overwrite_modal(sw, sh, tr, tg, tb)
    local ov = App.prestart_save_overwrite
    if not ov then return end

    local mw, mh = 740, 266
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 190)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 18, 28, 246)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    draw_centered_sprite_text(mx + mw / 2, my + 24, Locale.t("save_overwrite_title"), 255, 200, 75, 255, 0.82)

    local msg
    if ov.scope == "mod_base" then
        msg = Locale.t("save_overwrite_base_msg", ov.matched_name or ov.cup_name, ov.matched_file or ov.file_name)
    elseif ov.scope == "mod_custom" then
        msg = Locale.t("save_overwrite_mod_msg", ov.matched_name or ov.cup_name, ov.matched_file or ov.file_name)
    elseif ov.scope == "cross" then
        msg = Locale.t("save_overwrite_cross_msg", ov.matched_name or ov.cup_name, ov.matched_file or "cups/", "mod_cups/")
    else
        msg = Locale.t("save_overwrite_game_msg")
    end
    UI.draw_wrapped_centered(mx + mw / 2, my + 78, msg, mw - 64, 0.58, 240, 245, 255, 28)

    local btn_w, btn_h = 200, 54
    local btn_gap = 40
    local total_bw = btn_w * 2 + btn_gap
    local bx1 = mx + math.floor((mw - total_bw) / 2)
    local bx2 = bx1 + btn_w + btn_gap
    local by  = my + mh - 84

    UI.draw_action_button(bx1, by, btn_w, btn_h, Locale.t("yes"), nil, (ov.choice == 1), false, tr, tg, tb, 0.72)
    UI.draw_action_button(bx2, by, btn_w, btn_h, Locale.t("no"),  nil, (ov.choice == 2), false, tr, tg, tb, 0.72)
end

-- 5-second auto-closing (skippable via Enter/Esc/Pad) post-save confirmation box
function UI.draw_prestart_save_success_modal(dt, sw, sh, tr, tg, tb)
    local ss = App.prestart_save_success
    if not ss then
        App.prestart_mode = "RIGHT_MENU"
        return
    end

    ss.timer = (ss.timer or 5.0) - math.min(tonumber(dt) or 0, 0.1)
    if ss.timer <= 0 then
        App.prestart_save_success = nil
        App.prestart_mode = "RIGHT_MENU"
        return
    end

    local mw = math.min(860, sw - 80)
    local mh = 216
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 175)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 22, 30, 246)
    draw_frame(mx, my, mw, mh, 90, 215, 130, 255, 1.0)

    local title_str = Locale.t("save_success_box_title", ss.cup_name or "Cup")
    local fit_title = UI.truncate_ui_text(title_str, mw - 60, 0.84)
    draw_centered_sprite_text(mx + mw / 2, my + 32, fit_title, 255, 225, 85, 255, 0.84)

    local path_str = ss.file_path or ""
    local fit_path = UI.truncate_ui_text(path_str, mw - 60, 0.58)
    draw_centered_sprite_text(mx + mw / 2, my + 94, fit_path, 125, 240, 155, 255, 0.58)

    local secs_left = math.max(1, math.ceil(ss.timer))
    local hint_str = Locale.t("save_success_box_hint", secs_left)
    draw_centered_sprite_text(mx + mw / 2, my + mh - 46, hint_str, 185, 215, 255, 255, 0.54)
end

function UI.draw_prestart_settings(dt)
    if not ensure_gui_utility() then return end
    local sw, sh = ml.get_screen_size()
    local ox, oy, alpha, visible = UI.step_anim(dt, "PRE_START_SETTINGS", sw, sh)
    if not visible then return end
    UI.begin_xf(ox, oy, alpha)

    local tr, tg, tb = get_theme_rgb()
    local lay = UI.get_prestart_layout(sw, sh)

    local left_x, right_x = lay.left_x, lay.right_x
    local left_w, right_w = lay.left_w, lay.right_w
    local top_y, total_h, frame_h = lay.top_y, lay.total_h, lay.frame_h

    local right_focused = (App.prestart_mode == "RIGHT_MENU")

    -- Subtle dark backdrop behind both frames
    UI.rect(left_x - 8,  top_y - 8, left_w + 16,  total_h - 62, 16, 18, 28, 195)
    UI.rect(right_x - 8, top_y - 8, right_w + 16, total_h - 62, 16, 18, 28, 195)

    draw_frame(left_x,  top_y, left_w,  frame_h, tr, tg, tb, 255, 1.0)
    draw_frame(right_x, top_y, right_w, frame_h, tr, tg, tb, 255, 1.0)

    -- ====================================================================================================
    -- LEFT PANEL: CUP SUMMARY & INTERACTIVE TRACK LIST
    -- ====================================================================================================
    local cup = App.cup_data or { name = "Cup", base_name = "Cup", stages = {}, has_special_dir = false }
    local stages = cup.stages or {}
    local lx = lay.lx

    draw_ui_text(lx, lay.header_y, Locale.ts("cup_summary"), 255, 215, 70, 255, 0.86)

    local _, _, title_suffix_kind = UI.get_effective_cup_title()
    local base_title = cup.base_name or cup.name or "Cup"
    local suffix_plain = title_suffix_kind and (" (" .. title_suffix_kind .. ")") or ""
    local suffix_colored = ""
    if title_suffix_kind == "MOD" then
        suffix_colored = " {FF8855}(MOD){FFFFFF}"
    elseif title_suffix_kind == "CR" then
        suffix_colored = " {FFCC44}(CR){FFFFFF}"
    end
    local title_sc = 0.90
    local suffix_px = (suffix_plain ~= "") and (measure_ui_text(sprite_safe(suffix_plain), title_sc) or 0) or 0
    local fit_base = UI.truncate_ui_text(base_title, math.max(80, (left_w - 56) - suffix_px), title_sc)
    draw_ui_text(lx, lay.title_y, sprite_safe(fit_base .. suffix_colored), 255, 255, 255, 255, title_sc)

    local tracks_hdr_txt = UI.format_tracks_count(#stages)
    if lay.missing_count and lay.missing_count > 0 then
        tracks_hdr_txt = tracks_hdr_txt .. "  {FF6666}" .. Locale.t("prestart_missing_count", lay.missing_count) .. "{FFFFFF}"
    end
    draw_ui_text(lx, lay.tracks_hdr_y, sprite_safe(tracks_hdr_txt), 150, 200, 255, 255, 0.70)

    -- Scrollable, selectable track list viewport
    App.prestart_track_scroll = clamp(App.prestart_track_scroll or 0, 0, lay.max_scroll)
    local tcfg          = UI.PRESTART_TRACK_CFG
    local has_scrollbar = (lay.max_scroll > 0)
    local row_x         = left_x + 22
    local row_w         = left_w - 44 - (has_scrollbar and 16 or 0)
    local row_h         = lay.track_row_h
    local row_pad_y     = math.floor((tcfg.row_gap or 10) / 2)
    local row_box_h     = row_h - (row_pad_y * 2)
    local sel_x         = row_x + (tcfg.sel_inset_x or 4)
    local sel_w         = row_w - ((tcfg.sel_inset_x or 4) * 2)
    local sel_inset_y   = tcfg.sel_inset_y or 11
    local sel_h         = math.max(24, row_h - (sel_inset_y * 2))
    local sel_thick     = tcfg.sel_thickness or 0.48
    local thumb_w       = tcfg.thumb_w or 72
    local thumb_h       = tcfg.thumb_h or 48
    local name_sc       = tcfg.text_scale or 0.84
    local sub_sc        = tcfg.sub_scale or 0.44
    local add_sc        = tcfg.add_scale or 0.80
    local num_col_w     = tcfg.num_col_w or 62
    local _, name_th    = measure_ui_text("Ag", name_sc)
    name_th             = (name_th and name_th > 0) and name_th or 20
    local _, sub_th     = measure_ui_text("Ag", sub_sc)
    sub_th              = (sub_th and sub_th > 0) and sub_th or 11
    local sub_gap       = 5
    local _, add_th     = measure_ui_text("Ag", add_sc)
    add_th              = (add_th and add_th > 0) and add_th or 19

    local track_sel_active = (App.prestart_mode == "LEFT_TRACKS"
        or App.prestart_mode == "TRACK_ACTION_MENU"
        or App.prestart_mode == "EDIT_MAP"
        or App.prestart_mode == "EDIT_LAPS"
        or App.prestart_mode == "MOVE_MAP")
    local adding_new_active = (App.prestart_mode == "EDIT_MAP" and App.prestart_editor and App.prestart_editor.add_new == true)

    if UI.set_clip(left_x + 12, lay.list_top, left_w - 24, lay.viewport_h) then
        local first_row = App.prestart_track_scroll + 1
        local last_row  = math.min(lay.total_rows, App.prestart_track_scroll + lay.visible_rows)
        for row_idx = first_row, last_row do
            local ry = lay.list_top + (row_idx - first_row) * row_h
            local is_add_row = (lay.show_add_row and row_idx == #stages + 1)

            if is_add_row then
                local add_sel = track_sel_active and ((App.prestart_track_cursor == row_idx) or adding_new_active)
                local at_cap = (#stages >= MAX_CUP_STAGES)
                if add_sel then
                    if at_cap then
                        draw_panel(sel_x, ry + sel_inset_y, sel_w, sel_h, 130, 120, 75, 215, sel_thick)
                    else
                        draw_panel(sel_x, ry + sel_inset_y, sel_w, sel_h, 230, 194, 0, 220, sel_thick)
                    end
                else
                    UI.rect(row_x + 2, ry + row_pad_y, row_w - 4, row_box_h, 28, 34, 52, 145)
                end
                local add_lbl = at_cap and Locale.t("add_new_track_max", MAX_CUP_STAGES) or Locale.t("add_new_track")
                local add_safe = sprite_safe(add_lbl)
                local max_add_w = math.max(100, sel_w - 24)
                local raw_add_w = measure_ui_text(add_safe, add_sc) or 0
                local use_add_sc = (raw_add_w > max_add_w and raw_add_w > 0) and (add_sc * (max_add_w / raw_add_w)) or add_sc
                local _, use_add_th = measure_ui_text("Ag", use_add_sc)
                use_add_th = (use_add_th and use_add_th > 0) and use_add_th or add_th
                local ar = at_cap and (add_sel and 235 or 175) or (add_sel and 255 or 160)
                local ag = at_cap and (add_sel and 235 or 180) or (add_sel and 255 or 230)
                local ab = at_cap and (add_sel and 245 or 195) or (add_sel and 255 or 255)
                UI.draw_centered_shadowed_text(row_x + row_w / 2, ry + math.floor((row_h - use_add_th) / 2), add_lbl, ar, ag, ab, 255, use_add_sc, add_sel)
            else
                local st = stages[row_idx]
                if st then
                    local is_missing = CupParser.is_stage_missing(st)
                    local is_moving = (App.prestart_mode == "MOVE_MAP" and App.prestart_track_cursor == row_idx)
                    local is_sel = track_sel_active and (not adding_new_active) and (App.prestart_track_cursor == row_idx)
                    local row_shadow = (is_sel or is_moving)

                    if is_moving then
                        draw_panel(sel_x, ry + sel_inset_y, sel_w, sel_h, 55, 145, 215, 235, sel_thick)
                    elseif is_sel then
                        if is_missing then
                            draw_panel(sel_x, ry + sel_inset_y, sel_w, sel_h, 195, 58, 58, 225, sel_thick)
                        else
                            draw_panel(sel_x, ry + sel_inset_y, sel_w, sel_h, 230, 194, 0, 215, sel_thick)
                        end
                    elseif is_missing then
                        UI.rect(row_x + 2, ry + row_pad_y, row_w - 4, row_box_h, 58, 22, 28, 178)
                    elseif row_idx % 2 == 0 then
                        UI.rect(row_x + 2, ry + row_pad_y, row_w - 4, row_box_h, 24, 30, 46, 145)
                    else
                        UI.rect(row_x + 2, ry + row_pad_y, row_w - 4, row_box_h, 32, 38, 56, 145)
                    end

                    local text_y = ry + math.floor((row_h - name_th) / 2)
                    local num_str = string.format("%2d.", row_idx)
                    local nr = row_shadow and 255 or (is_missing and 255 or 185)
                    local ng = row_shadow and 255 or (is_missing and 140 or 205)
                    local nb = row_shadow and 255 or (is_missing and 140 or 235)
                    UI.draw_shadowed_text(row_x + 10, text_y, num_str, nr, ng, nb, 255, name_sc, row_shadow)

                    local thumb_x = row_x + num_col_w
                    local thumb_y = ry + math.floor((row_h - thumb_h) / 2)
                    local move_badge_w = 0
                    if is_moving then
                        local mb = sprite_safe("^ " .. Locale.t("move_map_badge") .. " v")
                        move_badge_w = (measure_ui_text(mb, 0.56) or 92) + 12
                        UI.draw_shadowed_text(row_x + row_w - move_badge_w, ry + math.floor((row_h - 14) / 2), mb, 255, 240, 130, 255, 0.56, true)
                    end

                    local text_x = thumb_x + thumb_w + 14
                    if is_missing then
                        UI.rect(thumb_x - 2, thumb_y - 2, thumb_w + 4, thumb_h + 4, 195, 65, 65, 210)
                        UI.rect(thumb_x, thumb_y, thumb_w, thumb_h, 34, 14, 18, 255)
                        draw_centered_sprite_text(thumb_x + thumb_w / 2, thumb_y + math.floor((thumb_h - 18) / 2), "?", 255, 110, 110, 255, 0.72)

                        local raw_name = st.folder or st.name or "?"
                        local miss_tag = Locale.t("cup_stage_missing")
                        local miss_sc  = math.min(0.84, name_sc + 0.06)
                        local miss_w   = (measure_ui_text(sprite_safe("  " .. miss_tag), miss_sc) or 100)
                        local max_raw_w = math.max(60, (row_x + row_w - 12 - move_badge_w) - text_x - miss_w)
                        local fit_raw  = UI.truncate_ui_text(raw_name, max_raw_w, name_sc)
                        local raw_w    = measure_ui_text(fit_raw, name_sc) or 0
                        UI.draw_shadowed_text(text_x, text_y, fit_raw, is_sel and 255 or 235, is_sel and 245 or 195, is_sel and 245 or 195, 255, name_sc, row_shadow)
                        local _, m_th = measure_ui_text("Ag", miss_sc)
                        m_th = (m_th and m_th > 0) and m_th or 20
                        local mr, mg, mb_c = is_sel and 255 or 255, is_sel and 230 or 78, is_sel and 160 or 78
                        UI.draw_shadowed_text(text_x + raw_w + 12, ry + math.floor((row_h - m_th) / 2), sprite_safe(miss_tag), mr, mg, mb_c, 255, miss_sc, row_shadow)
                    else
                        UI.draw_track_gfx_thumb(st, thumb_x, thumb_y, thumb_w, thumb_h, 255)

                        local eff_laps = ((App.opt_laps_override or 0) > 0) and App.opt_laps_override or st.laps
                        local dir_tag  = UI.get_stage_dir_tag(st)
                        local dir_plain   = dir_tag and (" [" .. dir_tag .. "]") or ""
                        local dir_colored = dir_tag and (" {FFBB55}[" .. dir_tag .. "]{FFFFFF}") or ""
                        local laps_txt    = sprite_safe("(" .. Locale.t("laps_short", eff_laps) .. ")")
                        local laps_w      = measure_ui_text(laps_txt, name_sc) or 48
                        local right_edge  = row_x + row_w - 14 - move_badge_w
                        local laps_x      = right_edge - laps_w
                        local dir_w       = measure_ui_text(sprite_safe(dir_plain), name_sc) or 0
                        local max_col_w   = math.max(60, (laps_x - 14) - text_x)
                        local max_name_w  = math.max(60, max_col_w - dir_w)
                        local fit_tname   = UI.truncate_ui_text(st.name or "", max_name_w, name_sc)
                        local line_str    = fit_tname .. dir_colored
                        local track_meta  = UI.format_track_meta(st.level_id, st.reversed == true)
                        if track_meta then
                            local block_top = ry + math.floor((row_h - (name_th + sub_gap + sub_th)) / 2)
                            UI.draw_shadowed_text(text_x, block_top, sprite_safe(line_str), row_shadow and 255 or 245, row_shadow and 255 or 245, row_shadow and 255 or 245, 255, name_sc, row_shadow)
                            local fit_meta = UI.truncate_ui_text(track_meta, max_col_w, sub_sc)
                            local sr, sg, sb = row_shadow and 238 or 152, row_shadow and 242 or 166, row_shadow and 250 or 192
                            UI.draw_shadowed_text(text_x, block_top + name_th + sub_gap, fit_meta, sr, sg, sb, 255, sub_sc, row_shadow)
                        else
                            UI.draw_shadowed_text(text_x, text_y, sprite_safe(line_str), row_shadow and 255 or 245, row_shadow and 255 or 245, row_shadow and 255 or 245, 255, name_sc, row_shadow)
                        end
                        UI.draw_shadowed_text(laps_x, text_y, laps_txt, row_shadow and 175 or 150, row_shadow and 230 or 200, 255, 255, name_sc, row_shadow)
                    end
                end
            end
        end
        UI.clear_clip()
    end

    if has_scrollbar then
        local sb_x = left_x + left_w - 26
        local vis_ratio = lay.visible_rows / math.max(1, lay.total_rows)
        draw_scrollbar(sb_x, lay.list_top + 2, 8, lay.viewport_h - 4, App.prestart_track_scroll, lay.max_scroll, vis_ratio, tr, tg, tb)
    end

    if lay.has_note then
        local ny = lay.note_top_y
        if lay.has_missing_note then
            local fit_miss = UI.truncate_ui_text(Locale.t("prestart_missing_note"), left_w - 56, 0.50)
            draw_ui_text(lx, ny, fit_miss, 255, 105, 105, 255, 0.50)
            ny = ny + 22
        end
        if lay.has_dir_note then
            local fit_note = UI.truncate_ui_text(Locale.t("note_normal_dir"), left_w - 56, 0.50)
            draw_ui_text(lx, ny, fit_note, 255, 195, 80, 255, 0.50)
        end
    end

    -- Bottom-aligned Players summary (1-4 players ready; highlights cars violating active Player Car Class)
    local p_hdr_key = (lay.pcount == 1) and "player_header" or "players_header"
    draw_ui_text(lx, lay.py_hdr, Locale.ts(p_hdr_key), 150, 200, 255, 255, 0.70)
    local active_player_pool = CustomCpuClasses.get_player_allowed_pool(App.opt_player_class_idx, cup)
    local card_y = lay.py_hdr + lay.players_hdr_h
    local p_text_max_w = left_w - 116
    for p = 1, lay.pcount do
        local hp = App.human_players[p]
        if hp then
            local py_row = card_y + (p - 1) * lay.player_row_h
            local is_invalid_car = (not active_player_pool.unrestricted)
                and (active_player_pool.model_set ~= nil)
                and (not active_player_pool.model_set[hp.model_id])
            if is_invalid_car then
                UI.rect(lx - 2, py_row - 2, left_w - 52, 46, 98, 24, 28, 165)
            end
            draw_carbox_by_model(hp.model_id, lx + 4, py_row, 42, 42, 255, 255, 255, 255)
            local pcol = PLAYER_COLORS[p] or "{FFFFFF}"
            local cname = CarCatalogCache.get_car_name(hp.model_id, "Car")
            local inv_suf = is_invalid_car and (" {FF6666}" .. Locale.t("prestart_player_invalid_tag") .. "{FFFFFF}") or ""
            local txt = (lay.pcount >= 2)
                and string.format("%sP%d: %s{FFFFFF} - %s%s", pcol, p, hp.name, cname, inv_suf)
                or string.format("%s%s{FFFFFF} - %s%s", pcol, hp.name, cname, inv_suf)
            local fit_p = UI.truncate_colored_text(txt, p_text_max_w, 0.64)
            draw_ui_text(lx + 56, py_row + 10, fit_p, 255, 255, 255, 255, 0.64)
        end
    end

    -- ====================================================================================================
    -- RIGHT PANEL: CHAMPIONSHIP RULES & ACTION BUTTONS
    -- ====================================================================================================
    local rx = right_x + 32
    local ry = top_y + 24
    draw_ui_text(rx, ry, Locale.ts("settings_header"), 255, 215, 70, 255, 0.86)

    local base_cfg = UI.get_cup_baseline(cup)
    local total_selected_cars = lay.pcount + App.opt_cpu_count
    local cpu_is_default = (App.opt_cpu_count == base_cfg.cpu_count)
    local cpu_val
    if cpu_is_default then
        cpu_val = Locale.t("cars_default_fmt", total_selected_cars, App.opt_cpu_count)
    else
        cpu_val = Locale.t("cars_total_fmt", total_selected_cars, App.opt_cpu_count)
    end

    local laps_is_default = ((App.opt_laps_override or 0) == (base_cfg.laps_override or 0))
    local laps_val = ((App.opt_laps_override or 0) == 0)
        and Locale.t("val_per_stage")
        or Locale.t("laps_forced_fmt", App.opt_laps_override)

    local scheme = App.point_schemes[App.opt_scheme_idx] or App.point_schemes[1]
    local scheme_val = scheme and scheme.name or Locale.t("scheme_cup")
    local scheme_is_default = ((App.opt_scheme_idx or 1) == (base_cfg.scheme_idx or 1))
    local scheme_is_file = (scheme ~= nil and scheme.id ~= nil and scheme.id:sub(1, 7) == "CUSTOM_")

    local pickups_is_default = ((App.opt_pickups == true) == (base_cfg.pickups == true))
    local pickups_val = App.opt_pickups and Locale.t("val_on") or Locale.t("val_off")

    App.opt_player_class_idx = CustomCpuClasses.sanitize_player_class_idx(App.opt_player_class_idx, cup)
    local pcls_is_default = ((App.opt_player_class_idx or 1) == (base_cfg.player_class_idx or 1))
        and (not (cup and cup.player_class_forced_any))
    local pcustom_cls = CustomCpuClasses.get_player_by_idx(App.opt_player_class_idx)
    local pcls_is_file = (pcustom_cls ~= nil and not pcustom_cls.is_cup_embedded)
    local pcls_val = CustomCpuClasses.get_player_display_name(App.opt_player_class_idx)
    local pcls_missing_tag = (pcustom_cls and pcustom_cls.has_missing) and Locale.t("cls_missing_cars") or nil

    App.opt_cpu_class_idx = sanitize_cpu_class_idx(App.opt_cpu_class_idx)

    local cls_is_default = ((App.opt_cpu_class_idx or 1) == (base_cfg.cpu_class_idx or 1))
    local custom_cls = CustomCpuClasses.get_by_idx(App.opt_cpu_class_idx)
    local _, eff_cpu_custom_cls, pool_forced_custom =
        CustomCpuClasses.resolve_effective_cpu_class(App.opt_cpu_class_idx, App.opt_player_class_idx)
    local cls_is_file = (custom_cls ~= nil and not custom_cls.is_cup_embedded)
    if pool_forced_custom then
        App.opt_allow_custom = true
    end

    local cls_val = CustomCpuClasses.get_display_name(App.opt_cpu_class_idx)
    local cls_missing_tag = (eff_cpu_custom_cls and eff_cpu_custom_cls.has_missing) and Locale.t("cls_missing_cars") or nil

    local pool_is_default = ((App.opt_allow_custom == true) == (base_cfg.allow_custom == true))
    local pool_val
    if pool_forced_custom then
        pool_val = Locale.t("pool_custom_forced")
    else
        pool_val = App.opt_allow_custom and Locale.t("pool_custom") or Locale.t("pool_stock")
    end
    local skins_is_default = ((App.opt_cpu_custom_skins == true) == (base_cfg.cpu_custom_skins == true))
    local skins_val = App.opt_cpu_custom_skins and Locale.t("skins_custom") or Locale.t("skins_stock")

    -- Value color tier: "default" = Gold (Saved in Cup / baseline), "mod" = Light Blue (#66CCFF, changed over Cup), "file" = Light Green (#66EE88, Mod .txt)
    local scheme_tier = scheme_is_default and "default" or (scheme_is_file and "file" or "mod")
    local pcls_tier   = pcls_is_default and "default" or (pcls_is_file and "file" or "mod")
    local cls_tier    = cls_is_default and "default" or (cls_is_file and "file" or "mod")
    local pool_tier   = pool_is_default and "default" or "mod"
    local skins_tier  = skins_is_default and "default" or "mod"

    local items = {
        { label = Locale.t("opt_cpus"),         value = "< " .. cpu_val .. " >",     color_tier = cpu_is_default and "default" or "mod" },
        { label = Locale.t("opt_laps"),         value = "< " .. laps_val .. " >",    color_tier = laps_is_default and "default" or "mod" },
        { label = Locale.t("opt_points"),       value = scheme_val, wrap_arrows = true, color_tier = scheme_tier },
        { label = Locale.t("opt_pickups"),      value = "< " .. pickups_val .. " >", color_tier = pickups_is_default and "default" or "mod" },
        { label = Locale.t("opt_player_class"), value = pcls_val, wrap_arrows = true, missing_tag = pcls_missing_tag, color_tier = pcls_tier },
        { label = Locale.t("opt_cpu_class"),    value = cls_val,  wrap_arrows = true, missing_tag = cls_missing_tag,  color_tier = cls_tier },
        { label = Locale.t("opt_cpu_pool"),     value = pool_forced_custom and pool_val or ("< " .. pool_val .. " >"), locked = pool_forced_custom and (not pool_is_default), color_tier = pool_tier },
        { label = Locale.t("opt_cpu_skins"),    value = "< " .. skins_val .. " >",   color_tier = skins_tier },
    }

    local bcfg         = UI.PRESTART_BTN_CFG
    local start_btn_h  = bcfg.start_h
    local start_btn_y  = (top_y + frame_h) - bcfg.start_bottom_pad - start_btn_h
    local act_btn_h    = bcfg.act_h
    local act_btn_y    = start_btn_y - bcfg.act_v_gap - act_btn_h
    local list_top     = ry + 50
    local pts_res_h    = 40
    local avail_h      = math.max(210, (act_btn_y - pts_res_h) - list_top)
    local row_step     = clamp(math.floor(avail_h / #items), 38, 66)
    local sel_h        = clamp(row_step - 10, 32, 54)
    local box_h        = clamp(row_step - 16, 28, 46)
    local row_scale    = (row_step < 52) and 0.62 or 0.70
    local _, row_th    = measure_ui_text("Ag", row_scale)
    row_th             = (row_th and row_th > 0) and row_th or math.floor(24 * row_scale)

    local row_y = list_top
    for idx, item in ipairs(items) do
        local selected = right_focused and (App.prestart_cursor == idx)
        if selected then
            draw_panel(right_x + 20, row_y - 4, right_w - 40, sel_h, 230, 194, 0, 210, 0.8)
        else
            UI.rect(right_x + 24, row_y - 1, right_w - 48, box_h, 28, 34, 52, 140)
        end
        local text_y = row_y - 1 + math.floor((box_h - row_th) / 2)
        local lr, lg, lb = selected and 255 or 190, selected and 255 or 210, selected and 255 or 235
        local lbl_safe = sprite_safe(item.label)
        local lbl_w = measure_ui_text(lbl_safe, row_scale) or 0
        UI.draw_shadowed_text(rx + 6, text_y, lbl_safe, lr, lg, lb, 255, row_scale, selected)

        local val_right_x = right_x + right_w - 38
        local max_val_w   = math.max(80, val_right_x - (rx + 6 + lbl_w + 18))
        local vr, vg, vb  = selected and 255 or 255, selected and 250 or 240, selected and 190 or 140 -- "default": Gold (Cup/Stock default)
        if item.locked then
            vr, vg, vb = selected and 175 or 120, selected and 225 or 185, selected and 250 or 225
        elseif item.color_tier == "file" then
            vr, vg, vb = selected and 145 or 102, selected and 255 or 238, selected and 165 or 136 -- Light Green (#66EE88, Mod .txt)
        elseif item.color_tier == "mod" then
            vr, vg, vb = selected and 155 or 102, selected and 235 or 204, 255 -- Light Blue (#66CCFF, Mod preset/override)
        end

        if item.missing_tag then
            local tag_scale = math.max(0.50, row_scale - 0.08)
            local tag_safe  = sprite_safe(item.missing_tag)
            local tag_w, tag_th = measure_ui_text(tag_safe, tag_scale)
            tag_w  = tag_w or 100
            tag_th = (tag_th and tag_th > 0) and tag_th or math.floor(row_th * 0.88)
            local tag_gap = 10
            local tag_x   = val_right_x - tag_w
            local tag_y   = row_y - 1 + math.floor((box_h - tag_th) / 2)

            local inner_max = math.max(40, (max_val_w - tag_w - tag_gap) - (measure_ui_text("<  >", row_scale) or 36))
            local fit_inner = UI.truncate_ui_text(item.value, inner_max, row_scale)
            local val_safe  = "< " .. fit_inner .. " >"
            local vw = measure_ui_text(val_safe, row_scale) or 0
            UI.draw_shadowed_text(tag_x - tag_gap - vw, text_y, val_safe, vr, vg, vb, 255, row_scale, selected)

            if selected then
                UI.rect(tag_x - 5, tag_y - 2, tag_w + 10, tag_th + 4, 48, 12, 16, 200)
            end
            draw_ui_text(tag_x, tag_y, tag_safe, 255, 78, 78, 255, tag_scale)
        elseif item.wrap_arrows then
            local arrow_w   = measure_ui_text("<  >", row_scale) or 36
            local fit_inner = UI.truncate_ui_text(item.value, math.max(40, max_val_w - arrow_w), row_scale)
            local val_safe  = "< " .. fit_inner .. " >"
            local vw = measure_ui_text(val_safe, row_scale) or 0
            UI.draw_shadowed_text(val_right_x - vw, text_y, val_safe, vr, vg, vb, 255, row_scale, selected)
        else
            local val_safe = UI.truncate_ui_text(item.value, max_val_w, row_scale)
            local vw = measure_ui_text(val_safe, row_scale) or 0
            UI.draw_shadowed_text(val_right_x - vw, text_y, val_safe, vr, vg, vb, 255, row_scale, selected)
        end
        row_y = row_y + row_step
    end

    -- Active points preview strip (aligned above the Row 8 action buttons, dynamically fitted to panel width)
    local pts_scale = 0.60
    local _, pts_th = measure_ui_text("Ag", pts_scale)
    pts_th = (pts_th and pts_th > 0) and pts_th or math.floor(24 * pts_scale)
    local act_bleed = math.ceil(16 * (bcfg.act_thickness or 0.62))
    local pts_y = math.max(row_y + 4, act_btn_y - act_bleed - pts_th - 12)
    local pts_max_w = math.max(120, (right_x + right_w - 38) - (rx + 6))

    -- Context-aware Pool preview directly above the Points preview strip:
    -- shows Player Pool when Player Car Class (Row 5) is highlighted, and CPU Pool otherwise
    if bcfg.show_cpu_pool_preview ~= false then
        local cls_preview_y = pts_y - pts_th - 8
        if cls_preview_y >= row_y + 2 then
            local cls_preview, pr, pg, pb
            if right_focused and App.prestart_cursor == 5 then
                cls_preview, pr, pg, pb = UI.build_player_pool_preview(pcustom_cls, cup, pts_max_w, pts_scale)
            else
                cls_preview, pr, pg, pb = UI.build_cpu_pool_preview(custom_cls, cup, pts_max_w, pts_scale)
            end
            draw_ui_text(rx + 6, cls_preview_y, cls_preview, pr, pg, pb, 255, pts_scale)
        end
    end

    local pts_preview = format_points_preview(scheme and scheme.points or nil, "Points: ", pts_max_w, pts_scale)
    draw_ui_text(rx + 6, pts_y, pts_preview, 170, 215, 255, 255, pts_scale)

    -- ROW 9: 3 SIDE-BY-SIDE ACTION BUTTONS (Edit CUP Tracks | Save the Cup | Reset to Cup defaults)
    local act_row_selected = right_focused and (App.prestart_cursor == 9)
    local bar_x   = right_x + bcfg.bar_side_inset
    local bar_w   = right_w - (bcfg.bar_side_inset * 2)
    local btn_gap = bcfg.act_h_gap
    local abtn_w  = math.floor((bar_w - btn_gap * 2) / 3)
    local abtn_w3 = bar_w - abtn_w * 2 - btn_gap * 2 -- absorb rounding pixel cleanly

    local bx1 = bar_x
    local bx2 = bx1 + abtn_w + btn_gap
    local bx3 = bx2 + abtn_w + btn_gap

    local save_blocked = (#UI.get_save_cup_block_reasons() > 0)
    UI.draw_action_button(bx1, act_btn_y, abtn_w,  act_btn_h, Locale.t("btn_edit_tracks_l1"), Locale.t("btn_edit_tracks_l2"),
        act_row_selected and App.prestart_action_col == 1, false,        tr, tg, tb, bcfg.act_text_scale, bcfg.act_thickness)
    UI.draw_action_button(bx2, act_btn_y, abtn_w,  act_btn_h, Locale.t("btn_save_cup_l1"),    Locale.t("btn_save_cup_l2"),
        act_row_selected and App.prestart_action_col == 2, save_blocked, tr, tg, tb, bcfg.act_text_scale, bcfg.act_thickness)
    UI.draw_action_button(bx3, act_btn_y, abtn_w3, act_btn_h, Locale.t("btn_reset_cup_l1"),   Locale.t("btn_reset_cup_l2"),
        act_row_selected and App.prestart_action_col == 3, false,        tr, tg, tb, bcfg.act_text_scale, bcfg.act_thickness)

    -- ROW 9: START CHAMPIONSHIP BUTTON
    local start_selected = right_focused and (App.prestart_cursor == PRESTART_ITEM_COUNT)
    local start_blocked  = (#UI.get_start_cup_block_reasons() > 0)
    local start_btn_w = bar_w
    local start_btn_x = bar_x
    UI.draw_action_button(start_btn_x, start_btn_y, start_btn_w, start_btn_h, Locale.t("opt_start"), nil,
        start_selected, start_blocked, tr, tg, tb, bcfg.start_text_scale, bcfg.start_thickness)

    -- ====================================================================================================
    -- ACTIVE MODAL OVERLAYS (drawn in front of Pre-Start menu)
    -- ====================================================================================================
    if App.prestart_mode == "TRACK_ACTION_MENU" then
        UI.draw_prestart_track_action_modal(sw, sh, tr, tg, tb)
    elseif App.prestart_mode == "EDIT_MAP" then
        UI.draw_prestart_edit_map_modal(sw, sh, tr, tg, tb)
    elseif App.prestart_mode == "EDIT_LAPS" then
        UI.draw_prestart_edit_laps_modal(sw, sh, tr, tg, tb)
    elseif App.prestart_mode == "CONFIRM_RESET" then
        UI.draw_prestart_confirm_reset_modal(sw, sh, tr, tg, tb)
    elseif App.prestart_mode == "SAVE_BLOCKED" then
        UI.draw_prestart_save_blocked_modal(sw, sh, tr, tg, tb, "save_blocked_title")
    elseif App.prestart_mode == "START_BLOCKED" then
        UI.draw_prestart_save_blocked_modal(sw, sh, tr, tg, tb, "start_blocked_title")
    elseif App.prestart_mode == "SAVE_CUP_FORM" then
        UI.draw_prestart_save_cup_modal(sw, sh, tr, tg, tb)
    elseif App.prestart_mode == "SAVE_CONFIRM_OVERWRITE" then
        UI.draw_prestart_save_cup_modal(sw, sh, tr, tg, tb)
        UI.draw_prestart_save_overwrite_modal(sw, sh, tr, tg, tb)
    elseif App.prestart_mode == "SAVE_SUCCESS" then
        UI.draw_prestart_save_success_modal(dt, sw, sh, tr, tg, tb)
    end

    -- ====================================================================================================
    -- FOOTER HELPER BAR (context-aware for active Pre-Start mode)
    -- ====================================================================================================
    local hint_key = "prestart_hint"
    if App.prestart_mode == "LEFT_TRACKS" then
        local on_add_row = (cup and cup.stages and App.prestart_track_cursor == (#cup.stages + 1))
        hint_key = on_add_row and "prestart_hint_left_add" or "prestart_hint_left_tracks"
    elseif App.prestart_mode == "TRACK_ACTION_MENU" then
        hint_key = "prestart_hint_track_action"
    elseif App.prestart_mode == "EDIT_MAP" then
        local has_map_filter = (App.prestart_editor and (App.prestart_editor.search_text or "") ~= "")
        hint_key = has_map_filter and "prestart_hint_edit_map_clear" or "prestart_hint_edit_map"
    elseif App.prestart_mode == "EDIT_LAPS" then
        hint_key = "prestart_hint_edit_laps"
    elseif App.prestart_mode == "MOVE_MAP" then
        hint_key = "prestart_hint_move_map"
    elseif App.prestart_mode == "CONFIRM_RESET" then
        hint_key = "prestart_hint_confirm_reset"
    elseif App.prestart_mode == "SAVE_BLOCKED" or App.prestart_mode == "START_BLOCKED" then
        hint_key = "save_blocked_hint"
    elseif App.prestart_mode == "SAVE_CUP_FORM" then
        hint_key = "prestart_hint_save_form"
    elseif App.prestart_mode == "SAVE_CONFIRM_OVERWRITE" then
        hint_key = "prestart_hint_save_over"
    elseif App.prestart_mode == "SAVE_SUCCESS" then
        hint_key = "save_blocked_hint"
    elseif App.prestart_cursor == 9 then
        hint_key = "prestart_hint_actions"
    elseif App.prestart_cursor == PRESTART_ITEM_COUNT and lay.max_scroll > 0 then
        hint_key = "prestart_hint_start_scroll"
    elseif App.prestart_cursor == 1 or App.prestart_cursor == 2 then
        hint_key = "prestart_hint_fast"
    end

    local foot_y = top_y + total_h - (bcfg.footer_bottom_y or 44)
    UI.rect(left_x - 8, foot_y - 6, lay.total_w + 16, 52, 14, 16, 26, 200)
    draw_frame(left_x, foot_y, lay.total_w, 40, tr, tg, tb, 230, 0.7)
    local fit_hint = UI.truncate_ui_text(Locale.t(hint_key), lay.total_w - 32, 0.58)
    draw_centered_sprite_text(sw / 2, foot_y + 9, fit_hint, 200, 220, 255, 255, 0.58)
    UI.end_xf()
end

function UI.draw_gui5_restriction_banner()
    if App.state ~= "SELECT_CARS" then return end
    local gui = ml.get_gui and ml.get_gui() or -1
    if gui ~= 5 and gui ~= 24 then return end
    local pool = CustomCpuClasses.get_player_allowed_pool(App.opt_player_class_idx, App.cup_data)
    if pool.unrestricted then return end
    if not ensure_gui_utility() then return end

    local sw, sh = ml.get_screen_size()
    local tr, tg, tb = get_theme_rgb()
    local count = #(pool.models or {})
    local msg
    if count == 1 then
        msg = Locale.t("gui5_restricted_banner_one", pool.label or "")
    elseif count > 1 then
        msg = Locale.t("gui5_restricted_banner_many", pool.label or "", count)
    else
        msg = Locale.t("gui5_restricted_banner")
    end

    local sc = 0.60
    local safe_msg = sprite_safe(msg)
    local tw, th = measure_ui_text(safe_msg, sc)
    tw = tw or 420
    th = (th and th > 0) and th or 16
    local max_w = math.min(1180, sw - 96)
    local box_w = clamp(tw + 52, 420, max_w)
    local box_h = 40
    local bx = math.floor((sw - box_w) / 2)
    local by = sh - 62

    ml.draw_rect(bx - 6, by - 5, box_w + 12, box_h + 10, 14, 16, 26, 212)
    draw_frame(bx, by, box_w, box_h, tr, tg, tb, 240, 0.72)
    local fit_msg = UI.truncate_ui_text(msg, box_w - 32, sc)
    draw_centered_sprite_text(bx + box_w / 2, by + math.floor((box_h - th) / 2), fit_msg, 255, 222, 115, 255, sc)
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

function UI.draw_h_scrollbar(x, y, w, h, scroll_px, max_scroll_px, visible_ratio, tr, tg, tb)
    if max_scroll_px <= 0 then return end
    UI.rect(x, y, w, h, 24, 28, 42, 180)
    local thumb_w = math.max(36, math.floor(w * clamp(visible_ratio, 0.1, 1.0)))
    local frac = clamp(scroll_px / max_scroll_px, 0, 1)
    local thumb_x = x + math.floor((w - thumb_w) * frac)
    UI.rect(thumb_x, y, thumb_w, h, tr, tg, tb, 230)
end

-- Track preview image resolver (gfx/<folder>.png/.jpg/.bmp/.tga, levels/<folder>/, then Re-Volt default gfx/acclaim.bmp)
UI.track_gfx_cache = {
    scanned         = false,
    gfx_map         = {}, -- [lower_filename] = actual_filename
    paths           = {}, -- [lower_folder] = resolved_path or false
    default_checked = false,
    default_path    = false,
    dims            = {}, -- [path] = { w, h }
}

-- Flip track thumbnails natively via negative source UVs in ml.draw_image_part (test in rvgl.exe -dev).
-- If Modloader clamps negative src_w/src_h, set to false to keep thumbnail unflipped with a corner M/R/MR badge overlay.
UI.TRACK_THUMB_USE_UV_FLIP = true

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
            UI.track_gfx_cache.dims[path] = { iw, ih }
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
    local style = trim(tostring(Locale.t("ordinal_style") or "en"))
    local style_low = style:lower()
    if style_low == "dot" then
        return tostring(r) .. "."
    end
    if style_low ~= "en" and style:find("%%", 1) then
        local ok, formatted = pcall(string.format, style, r)
        if ok and formatted and formatted ~= "" then
            return formatted
        end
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

    local trunc_plain = UI.truncate_ui_text(plain, max_w, scale)
    local ell = ".."
    local keep_chars = #trunc_plain
    local has_ell = (keep_chars >= 2 and trunc_plain:sub(-2) == ell)
    if has_ell then
        keep_chars = keep_chars - 2
    end

    local out = {}
    local vis = 0
    local i = 1
    local n = #safe
    local had_tag = false
    while i <= n and vis < keep_chars do
        if safe:sub(i, i) == "{" then
            local tag = safe:sub(i, i + 7):match("^{%x%x%x%x%x%x}$")
            if tag then
                out[#out + 1] = tag
                had_tag = true
                i = i + 8
            else
                out[#out + 1] = "{"
                vis = vis + 1
                i = i + 1
            end
        else
            out[#out + 1] = safe:sub(i, i)
            vis = vis + 1
            i = i + 1
        end
    end
    if has_ell then
        out[#out + 1] = ell
    end
    if had_tag then
        out[#out + 1] = "{FFFFFF}"
    end
    return table.concat(out)
end

function UI.get_stage_dir_tag(stage)
    if not stage then return nil end
    local m = (stage.mirrored == true)
    local r = (stage.reversed == true)
    if m and r then return "MR" end
    if m then return "M" end
    if r then return "R" end
    return nil
end

function UI.draw_track_gfx_thumb(stage, x, y, w, h, alpha)
    local a = alpha or 255
    UI.rect(x - 2, y - 2, w + 4, h + 4, 80, 95, 130, math.floor(a * 0.7))
    UI.rect(x, y, w, h, 18, 22, 34, a)
    local path = UI.resolve_track_gfx_path(stage) or UI.resolve_default_track_gfx_path()
    local mirrored = (stage and stage.mirrored == true) or false
    local reversed = (stage and stage.reversed == true) or false
    local dir_tag  = UI.get_stage_dir_tag(stage)

    local drew_flipped = false
    if path then
        if (mirrored or reversed) and UI.TRACK_THUMB_USE_UV_FLIP and ml.draw_image_part then
            local dims = UI.track_gfx_cache.dims[path]
            if not dims and ml.measure_image then
                local iw, ih = ml.measure_image(path)
                if iw and ih and iw > 0 and ih > 0 then
                    dims = { iw, ih }
                    UI.track_gfx_cache.dims[path] = dims
                end
            end
            if dims and dims[1] > 0 and dims[2] > 0 then
                local iw, ih = dims[1], dims[2]
                local sx = mirrored and iw or 0
                local sw_src = mirrored and -iw or iw
                local sy = reversed and ih or 0
                local sh_src = reversed and -ih or ih
                UI.image_part(path, x, y, w, h, sx, sy, sw_src, sh_src, 255, 255, 255, a)
                drew_flipped = true
            end
        end
        if not drew_flipped then
            UI.image(path, x, y, w, h, 255, 255, 255, a)
        end
    else
        local lbl = (stage and stage.folder and stage.folder ~= "") and string.upper(stage.folder) or "TRACK"
        local fit = UI.truncate_ui_text(lbl, w - 8, 0.44)
        draw_centered_sprite_text(x + w / 2, y + (h - 14) / 2, fit, 145, 165, 200, a, 0.44)
    end

    -- Fallback corner badge overlay when M/R/MR is active and native UV flip is disabled/unavailable
    if dir_tag and not drew_flipped then
        local b_scale = (h >= 60) and 0.50 or 0.36
        local tw, th = measure_ui_text(dir_tag, b_scale)
        tw = (tw and tw > 0) and tw or (#dir_tag * 8)
        th = (th and th > 0) and th or 12
        local pad_x = (h >= 60) and 6 or 4
        local pad_y = (h >= 60) and 3 or 2
        local bw = math.min(w - 2, tw + pad_x * 2)
        local bh = math.min(h - 2, th + pad_y * 2)
        local bx = x + w - bw - 1
        local by = y + h - bh - 1
        UI.rect(bx, by, bw, bh, 12, 16, 26, math.floor(a * 0.86))
        draw_centered_sprite_text(bx + bw / 2, by + math.floor((bh - th) / 2), dir_tag, 255, 195, 70, a, b_scale)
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
    local ox, oy, alpha, visible, dim_factor = UI.step_anim(dt, "POST_RACE_STANDINGS", sw, sh)
    if not visible then return end

    -- Keep full-screen dim backdrop stationary while the framed standings window slides in/out
    local bg_dim_a = math.floor(175 * (dim_factor or 1.0))
    if bg_dim_a > 0 then
        ml.draw_rect(0, 0, sw, sh, 6, 8, 14, bg_dim_a)
    end
    UI.begin_xf(ox, oy, alpha)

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

    UI.rect(wx - 10, wy - 10, win_w + 20, win_h + 20, 12, 15, 24, 225)
    draw_frame(wx, wy, win_w, win_h, tr, tg, tb, 255, 1.0)

    -- Header
    local disp_stage = (App.state == "POST_RACE_FINAL" or App.state == "STAGE_TRANSITION_FADE" or App.state == "RETURNING_TO_PODIUM") and math.max(1, App.stage_index - 1) or App.stage_index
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

    local clip_ok = true
    if scrollable then
        clip_ok = UI.set_clip(wx + 16, list_top, win_w - 36, viewport_h)
    end

    if clip_ok then
        for _, row in ipairs(App.standings_rows) do
            row.visual_slot = row.visual_slot + (row.cur_rank - row.visual_slot) * lerp_rate
            local ry = list_top + (row.visual_slot - 1) * row_h - (scrollable and App.standings_scroll_visual or 0)

            if (not scrollable) or (ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4) then
                local entry = row.entry

                -- Row background highlight for humans
                if entry.is_human then
                    local pc = PLAYER_RGB[entry.player_id] or { 90, 180, 255 }
                    UI.rect(wx + 20, ry + 2, row_bg_w, row_h - 4, pc[1], pc[2], pc[3], 55)
                else
                    UI.rect(wx + 20, ry + 2, row_bg_w, row_h - 4, 30, 36, 52, 95)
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
                    if (App.player_count or 1) >= 2 then
                        name_str = pcol .. "[P" .. tostring(entry.player_id) .. "] " .. rc.hex .. entry.name
                    else
                        name_str = pcol .. entry.name
                    end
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
                elseif (App.state == "POST_RACE_FINAL" or App.state == "STAGE_TRANSITION_FADE" or App.state == "RETURNING_TO_PODIUM") and row.awarded_points > 0 then
                    draw_ui_text(col_add, text_y, "(+" .. tostring(row.awarded_points) .. ")", 150, 210, 160, 255, font_sc * 0.88)
                else
                    draw_ui_text(col_add, text_y, "+0", 140, 140, 150, 255, font_sc * 0.88)
                end
            end
        end

        if scrollable then
            UI.clear_clip()
        end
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
    UI.end_xf()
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
    local ox, oy, alpha, visible, dim_factor = UI.step_anim(dt, "PODIUM_STANDINGS", sw, sh)
    if not visible then return end

    -- Keep full-screen translucent backdrop stationary while the Stage 11 window slides in/out
    local bg_dim_a = math.floor(155 * (dim_factor or 1.0))
    if bg_dim_a > 0 then
        ml.draw_rect(0, 0, sw, sh, 6, 8, 14, bg_dim_a)
    end
    UI.begin_xf(ox, oy, alpha)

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

    UI.rect(wx - 10, wy - 10, win_w + 20, win_h + 20, 12, 15, 24, 215)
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

    local clip_ok = true
    if scrollable then
        clip_ok = UI.set_clip(wx + 16, list_top, win_w - 36, viewport_h)
    end

    if clip_ok then
        for idx, entry in ipairs(sorted) do
            local ry = list_top + (idx - 1) * row_h - (scrollable and App.podium_scroll_visual or 0)
            if (not scrollable) or (ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4) then
                if entry.is_human then
                    local pc = PLAYER_RGB[entry.player_id] or { 90, 180, 255 }
                    UI.rect(wx + 20, ry + 2, row_bg_w, row_h - 4, pc[1], pc[2], pc[3], 55)
                else
                    UI.rect(wx + 20, ry + 2, row_bg_w, row_h - 4, 30, 36, 52, 95)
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

        if scrollable then
            UI.clear_clip()
        end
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
    UI.end_xf()
end

function UI.draw_podium_race_summary(dt, sw, sh, tr, tg, tb, rt)
    local ox, oy, alpha, visible, dim_factor = UI.step_anim(dt, "PODIUM_SUMMARY", sw, sh)
    if not visible then return end

    -- Keep full-screen translucent backdrop stationary while the Stage 12 window slides down off-screen
    local bg_dim_a = math.floor(155 * (dim_factor or 1.0))
    if bg_dim_a > 0 then
        ml.draw_rect(0, 0, sw, sh, 6, 8, 14, bg_dim_a)
    end
    UI.begin_xf(ox, oy, alpha)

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

    UI.rect(wx - 10, wy - 10, win_w + 20, win_h + 20, 12, 15, 24, 218)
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
        if UI.set_clip(tracks_clip_x, hdr_top, tracks_clip_w, hdr_h) then
            local thumb_w = math.min(92, lay.track_col_w - 22)
            local thumb_h = 52
            for s = 1, m do
                local st = stages[s]
                local col_x = tracks_start_x + (s - 1) * lay.track_col_w - scroll_x_vis
                if col_x + lay.track_col_w >= tracks_clip_x - 4 and col_x <= tracks_clip_x + tracks_clip_w + 4 then
                    local col_mid = col_x + lay.track_col_w / 2
                    if s % 2 == 0 then
                        UI.rect(col_x, hdr_top, lay.track_col_w, hdr_h, 255, 255, 255, 10)
                    end
                    draw_centered_sprite_text(col_mid, hdr_top + 2, "#" .. tostring(s), 255, 215, 70, 255, 0.54)
                    UI.draw_track_gfx_thumb(st, math.floor(col_mid - thumb_w / 2), hdr_top + 24, thumb_w, thumb_h, 255)
                    local raw_tname = (st and st.name and st.name ~= "") and st.name or ((st and st.folder) or ("Track " .. tostring(s)))
                    local short_tname = UI.truncate_ui_text(raw_tname, lay.track_col_w - 10, 0.42)
                    draw_centered_sprite_text(col_mid, hdr_top + 82, short_tname, 185, 215, 255, 255, 0.42)
                end
            end
            UI.clear_clip()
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
    if UI.set_clip(row_bg_x - 2, list_top, row_bg_w + 4, viewport_h) then
        for idx, entry in ipairs(sorted) do
            local ry = list_top + (idx - 1) * row_h - scroll_y_vis
            if ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4 then
                if entry.is_human then
                    local pc = PLAYER_RGB[entry.player_id] or { 90, 180, 255 }
                    UI.rect(row_bg_x, ry + 2, row_bg_w, row_h - 4, pc[1], pc[2], pc[3], 58)
                elseif idx % 2 == 0 then
                    UI.rect(row_bg_x, ry + 2, row_bg_w, row_h - 4, 22, 27, 40, 100)
                else
                    UI.rect(row_bg_x, ry + 2, row_bg_w, row_h - 4, 32, 38, 56, 100)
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
        UI.clear_clip()
    end

    -- PASS 2: 2D Clipped Track Cells (Place + colored "(+pts)")
    if m > 0 then
        if UI.set_clip(tracks_clip_x, list_top, tracks_clip_w, viewport_h) then
            -- Subtle alternating column strips & vertical column gridlines
            for s = 1, m do
                local col_x = tracks_start_x + (s - 1) * lay.track_col_w - scroll_x_vis
                if col_x + lay.track_col_w >= tracks_clip_x - 4 and col_x <= tracks_clip_x + tracks_clip_w + 4 then
                    if s % 2 == 0 then
                        UI.rect(col_x, list_top, lay.track_col_w, viewport_h, 255, 255, 255, 9)
                    end
                    if s > 1 then
                        UI.rect(col_x, list_top, 1, viewport_h, 140, 165, 210, 36)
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

            UI.clear_clip()
        end
    end

    -- PASS 3: Vertically clipped Frozen Right Pane (Total Points)
    if UI.set_clip(right_x - 2, list_top, lay.right_w + 4, viewport_h) then
        UI.rect(right_x, list_top, lay.right_w, viewport_h, 230, 194, 0, 14)
        for idx, entry in ipairs(sorted) do
            local ry = list_top + (idx - 1) * row_h - scroll_y_vis
            if ry + row_h >= list_top - 4 and ry <= list_top + viewport_h + 4 then
                local _, th = measure_ui_text("0", font_sc)
                local text_y = ry + (row_h - (th or 20)) / 2
                local rc = get_standing_rank_color(idx)
                draw_centered_sprite_text(right_cx, text_y, tostring(entry.points or 0), rc.rgb[1], rc.rgb[2], rc.rgb[3], 255, font_sc)
            end
        end
        UI.clear_clip()
    end

    -- Crisp divider rules on top of row strips separating header, frozen panes, and track scroll area
    UI.rect(row_bg_x, list_top - 3, row_bg_w, 2, 230, 194, 0, 145)
    UI.rect(sep_l_x, hdr_top + 2, 1, (list_top + viewport_h) - (hdr_top + 2), 160, 190, 235, 115)
    UI.rect(sep_r_x, hdr_top + 2, 1, (list_top + viewport_h) - (hdr_top + 2), 230, 194, 0, 135)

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
    UI.end_xf()
end

function UI.draw_podium_csv_modal(dt, sw, sh, tr, tg, tb, rt)
    local modal = rt and rt.csv_modal or nil
    if not modal then return end

    if modal.mode == "SAVED" then
        modal.timer = (modal.timer or 5.0) - math.min(tonumber(dt) or 0, 0.1)
        if modal.timer <= 0 then
            rt.csv_modal = nil
            return
        end

        local mw = math.min(960, sw - 80)
        local mh = 286
        local mx = math.floor((sw - mw) / 2)
        local my = math.floor((sh - mh) / 2)

        ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 175)
        ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 22, 30, 246)
        draw_frame(mx, my, mw, mh, 90, 215, 130, 255, 1.0)

        local title_key = modal.already and "csv_export_already_title" or "csv_export_saved_title"
        local fit_title = UI.truncate_ui_text(Locale.t(title_key), mw - 60, 0.82)
        draw_centered_sprite_text(mx + mw / 2, my + 26, fit_title, 255, 225, 85, 255, 0.82)

        local dir_str = modal.dir_path or (Podium.CUP_RESULTS_REL .. "/")
        local fit_dir = UI.truncate_ui_text(Locale.t("csv_export_path_preview", dir_str), mw - 60, 0.54)
        draw_centered_sprite_text(mx + mw / 2, my + 86, fit_dir, 255, 255, 255, 255, 0.54)

        local fit_csv = UI.truncate_ui_text(modal.csv_name or "", mw - 60, 0.54)
        draw_centered_sprite_text(mx + mw / 2, my + 124, fit_csv, 105, 205, 255, 255, 0.54)

        local fit_pts = UI.truncate_ui_text(modal.pts_name or "", mw - 60, 0.54)
        draw_centered_sprite_text(mx + mw / 2, my + 162, fit_pts, 125, 240, 155, 255, 0.54)

        local secs_left = math.max(1, math.ceil(modal.timer))
        local hint_str = Locale.t("csv_export_saved_hint", secs_left)
        draw_centered_sprite_text(mx + mw / 2, my + mh - 48, hint_str, 185, 215, 255, 255, 0.54)
        return
    end

    -- mode == "EDIT": Editable filename modal pre-filled with auto-numbered default
    local mw = math.min(960, sw - 80)
    local mh = 344
    local mx = math.floor((sw - mw) / 2)
    local my = math.floor((sh - mh) / 2)

    ml.draw_rect(0, 0, sw, sh, 8, 10, 18, 175)
    ml.draw_rect(mx - 8, my - 8, mw + 16, mh + 16, 16, 20, 32, 246)
    draw_frame(mx, my, mw, mh, tr, tg, tb, 255, 1.0)

    local fit_title = UI.truncate_ui_text(Locale.t("csv_export_title"), mw - 60, 0.78)
    draw_centered_sprite_text(mx + mw / 2, my + 22, fit_title, 255, 225, 85, 255, 0.78)

    local row_y = my + 74
    local box_h = 46
    local sc    = 0.58
    local _, th = measure_ui_text("Ag", sc)
    th = (th and th > 0) and th or 16
    local ty = row_y + math.floor((box_h - th) / 2)

    draw_panel(mx + 26, row_y - 2, mw - 52, box_h + 4, 230, 194, 0, 220, 0.70)
    local lbl_safe = sprite_safe(Locale.t("csv_export_field_label"))
    UI.draw_shadowed_text(mx + 42, ty, lbl_safe, 255, 255, 255, 255, sc, true)

    local lbl_w = measure_ui_text(lbl_safe, sc) or 140
    local inp_x = mx + 56 + lbl_w
    local inp_w = (mx + mw - 42) - inp_x
    ml.draw_rect(inp_x, row_y + 4, inp_w, box_h - 8, 18, 22, 36, 230)

    local blink = (math.floor((ml.time_now() or 0) * 2.4) % 2 == 0)
    local caret = blink and "_" or " "
    local raw_name = modal.file_name or ""
    local suf_w = measure_ui_text(".csv", sc) or 50
    local fit_val = UI.truncate_ui_text(raw_name .. caret, math.max(60, inp_w - 22 - suf_w), sc)
    draw_ui_text(inp_x + 10, ty, sprite_safe(fit_val .. "{66CCFF}.csv{FFFFFF}"), 255, 245, 165, 255, sc)

    -- Live directory path (ending with '/') + separate filename preview lines & overwrite/error warning
    local stem = Podium.sanitize_csv_stem(raw_name)
    if modal.exists_checked_stem ~= stem then
        modal.exists_checked_stem = stem
        modal.exists_warn = (stem ~= "") and (
            ml.file_exists(Podium.CUP_RESULTS_REL .. "/" .. stem .. ".csv")
            or ml.file_exists(Podium.CUP_RESULTS_REL .. "/" .. stem .. "_Details.txt")
        ) or false
    end
    local dir_preview = Podium.CUP_RESULTS_REL .. "/"
    local fit_dir = UI.truncate_ui_text(Locale.t("csv_export_path_preview", dir_preview), mw - 60, 0.52)
    draw_centered_sprite_text(mx + mw / 2, my + 138, fit_dir, 255, 255, 255, 255, 0.52)

    local csv_preview = (stem ~= "") and (stem .. ".csv") or "<name>.csv"
    local pts_preview = (stem ~= "") and (stem .. "_Details.txt") or "<name>_Details.txt"
    draw_centered_sprite_text(mx + mw / 2, my + 172, UI.truncate_ui_text(csv_preview, mw - 60, 0.52), 105, 205, 255, 255, 0.52)
    draw_centered_sprite_text(mx + mw / 2, my + 206, UI.truncate_ui_text(pts_preview, mw - 60, 0.52), 125, 240, 155, 255, 0.52)

    if modal.error_msg and modal.error_msg ~= "" then
        local fit_err = UI.truncate_ui_text(modal.error_msg, mw - 60, 0.52)
        draw_centered_sprite_text(mx + mw / 2, my + 244, fit_err, 255, 105, 95, 255, 0.52)
    elseif modal.exists_warn then
        local fit_warn = UI.truncate_ui_text(Locale.t("csv_export_overwrite_warn"), mw - 60, 0.52)
        draw_centered_sprite_text(mx + mw / 2, my + 244, fit_warn, 255, 185, 75, 255, 0.52)
    end

    local fit_hint = UI.truncate_ui_text(Locale.t("csv_export_edit_hint"), mw - 60, 0.54)
    draw_centered_sprite_text(mx + mw / 2, my + mh - 46, fit_hint, 185, 215, 255, 255, 0.54)
end

function UI.draw_podium_overlay(dt)
    if not ensure_gui_utility() then return end
    local rt = Podium.rt
    if not rt then return end
    local sw, sh = ml.get_screen_size()
    local tr, tg, tb = get_theme_rgb()
    local sorted = App.podium_sorted or {}
    local p = rt.phase

    -- Stage 1, 2, 7: clean camera glides (no blocking UI)
    if p == "INIT_POSE" or p == "CAM_TO_START" or p == "CAM_TO_PODIUM" then
        return
    end

    -- Stage 11 / 12 exit slide-out down (plays concurrently over start of 3D EXIT_CAM_GLIDE, or standalone on 2D frontends)
    if p == "EXIT_CAM_GLIDE" then
        if UI.anim.active and UI.anim.kind == "slide_out" then
            if UI.anim.screen == "PODIUM_SUMMARY" then
                UI.draw_podium_race_summary(dt, sw, sh, tr, tg, tb, rt)
            elseif UI.anim.screen == "PODIUM_STANDINGS" then
                draw_podium_final_standings(dt, sw, sh, tr, tg, tb, rt)
            end
        end
        return
    end
    if p == "EXIT_SUMMARY_OUT" then
        if rt.exit_screen == "PODIUM_STANDINGS" then
            draw_podium_final_standings(dt, sw, sh, tr, tg, tb, rt)
        else
            UI.draw_podium_race_summary(dt, sw, sh, tr, tg, tb, rt)
        end
        return
    end

    -- Stage 3: "<Championship Name> [Cup] finished!"
    if p == "CUP_FINISHED" then
        local msg = Podium.format_cup_finished_text(App.cup_name)
        local safe = sprite_safe(msg)
        local tw = measure_ui_text(safe, 1.05) or 640
        local box_w = clamp(tw + 120, 620, sw - 120)
        local box_h = 104
        local bx = (sw - box_w) / 2
        local by = rt.is_3d and 92 or math.floor((sh - box_h) / 2 - 40)
        ml.draw_rect(bx - 8, by - 8, box_w + 16, box_h + 16, 12, 15, 24, 200)
        draw_frame(bx, by, box_w, box_h, 230, 194, 0, 255, 1.0)
        draw_bold_centered_text(sw / 2, by + 32, msg, 255, 225, 80, 255, 1.05)
        draw_podium_skip_hint(sw, sh)
        return
    end

    -- Custom Frontend Fallback: 2D Gold / Silver / Bronze Podium Cards (sequential 3rd -> 2nd -> 1st reveal + slide-down exit)
    if p == "FALLBACK_2D_CARDS" then
        local tm        = PODIUM_CONFIG.timings or {}
        local anim_sec  = math.max(0.05, tm.cards_2d_anim_sec or 0.38)
        local flash_sec = math.max(0.10, tm.cards_2d_flash_sec or 0.85)
        local c2d       = rt.cards_2d

        local exit_oy = 0
        if c2d and c2d.exiting then
            local exit_dur = math.max(0.001, (MENU_ANIM_CONFIG and MENU_ANIM_CONFIG.slide_duration) or 0.35)
            local et = clamp((c2d.exit_elapsed or 0) / exit_dur, 0.0, 1.0)
            exit_oy = math.floor(sh * et)
        end

        local top_w = math.min(1040, sw - 120)
        local top_x = (sw - top_w) / 2
        UI.begin_xf(0, exit_oy, 1.0)
        UI.rect(top_x - 6, 34, top_w + 12, 84, 12, 15, 24, 195)
        draw_frame(top_x, 38, top_w, 76, 230, 194, 0, 255, 0.9)
        draw_centered_sprite_text(sw / 2, 58, Podium.format_cup_finished_text(App.cup_name), 255, 225, 80, 255, 0.88)
        UI.end_xf()

        -- Vertically center the podium cluster so the 3rd-place box midpoint sits at sh/2 (with aligned bottoms)
        local h3 = 300
        local bottom_y = math.floor(sh / 2 + h3 / 2)
        local min_bottom = 126 + 390
        local max_bottom = sh - 66
        if min_bottom <= max_bottom then
            bottom_y = clamp(bottom_y, min_bottom, max_bottom)
        end

        local podium_cfg = {
            { place = 2, label = podium_text("place_2nd", "podium_place_2nd"), col = { 200, 210, 225 }, offset_x = -330, h = 340 },
            { place = 1, label = podium_text("place_1st", "podium_place_1st"), col = { 245, 205,  45 }, offset_x =    0, h = 390 },
            { place = 3, label = podium_text("place_3rd", "podium_place_3rd"), col = { 205, 130,  70 }, offset_x =  330, h = 300 },
        }
        for _, cfg in ipairs(podium_cfg) do
            local r   = sorted[cfg.place]
            local pst = c2d and c2d.places and c2d.places[cfg.place]
            if r and (not c2d or (pst and pst.box_shown)) then
                local cw = 290
                local cx = (sw / 2) + cfg.offset_x - (cw / 2)
                local cy = bottom_y - cfg.h

                local box_t = pst and clamp((pst.box_elapsed or 0) / anim_sec, 0.0, 1.0) or 1.0
                local box_inv = 1.0 - box_t
                local box_ease = 1.0 - (box_inv * box_inv * box_inv)
                local box_oy = math.floor((1.0 - box_ease) * 34)

                -- Step a/c/e: Card frame + place header fade & rise smoothly into place
                UI.begin_xf(0, box_oy + exit_oy, box_ease)
                UI.rect(cx - 6, cy - 6, cw + 12, cfg.h + 12, 14, 18, 30, 210)
                draw_frame(cx, cy, cw, cfg.h, cfg.col[1], cfg.col[2], cfg.col[3], 255, 1.0)

                -- Brief golden highlight flash when 1st-place winner content is revealed
                if cfg.place == 1 and c2d and c2d.winner_flash ~= nil then
                    local ft = c2d.winner_flash / flash_sec
                    if ft < 1.0 then
                        local intensity
                        if ft < 0.15 then
                            intensity = ft / 0.15
                        else
                            local rem = 1.0 - (ft - 0.15) / 0.85
                            intensity = rem * rem
                        end
                        UI.rect(cx + 2, cy + 2, cw - 4, cfg.h - 4, 255, 225, 95, math.floor(115 * intensity))
                        draw_frame(cx - 3, cy - 3, cw + 6, cfg.h + 6, 255, 240, 140, math.floor(200 * intensity), 1.0)
                    end
                end

                if cfg.place == 1 then
                    draw_bold_centered_text(cx + cw / 2, cy + 20, cfg.label, cfg.col[1], cfg.col[2], cfg.col[3], 255, 1.05)
                else
                    draw_centered_sprite_text(cx + cw / 2, cy + 20, cfg.label, cfg.col[1], cfg.col[2], cfg.col[3], 255, 0.90)
                end
                UI.end_xf()

                -- Step b/d/f: Carbox + racer name + points fade & drop gently in
                if not c2d or (pst and pst.content_shown) then
                    local cnt_t = pst and clamp((pst.content_elapsed or 0) / anim_sec, 0.0, 1.0) or 1.0
                    local cnt_inv = 1.0 - cnt_t
                    local cnt_ease = 1.0 - (cnt_inv * cnt_inv * cnt_inv)
                    local cnt_oy = -math.floor((1.0 - cnt_ease) * 26)

                    UI.begin_xf(0, box_oy + cnt_oy + exit_oy, box_ease * cnt_ease)
                    draw_carbox_by_model(r.model_id, cx + (cw - 132) / 2, cy + 72, 132, 132, 255, 255, 255, 255)
                    draw_centered_sprite_text(cx + cw / 2, cy + 218, format_podium_racer_name(r, rt.human_count), 255, 255, 255, 255, 0.74)
                    draw_centered_sprite_text(cx + cw / 2, cy + 254, string.format("%d %s", r.points or 0, Locale.t("pts_short")), 255, 225, 90, 255, 0.70)
                    UI.end_xf()
                end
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

        local function draw_msg_block(top_y, m, line1, col1, line2, col2, block_idx)
            local alpha = Podium.get_msg_block_alpha(rt, block_idx)
            if alpha <= 0.001 then return end
            UI.begin_xf(0, 0, alpha)
            UI.rect((sw - m.box_w) / 2, top_y, m.box_w, m.box_h, bg[1], bg[2], bg[3], bg[4])
            local y1 = top_y + pad_y
            draw_bold_centered_text(sw / 2, y1, line1, col1[1], col1[2], col1[3], 255, m.sc1)
            if line2 and line2 ~= "" and m.sc2 then
                local y2 = y1 + m.h1 + inner_gap
                draw_bold_centered_text(sw / 2, y2, line2, col2[1], col2[2], col2[3], 255, m.sc2)
            end
            UI.end_xf()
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
                draw_msg_block(y1_top, measured[1], blocks[1].line1, blocks[1].col1, nil, nil, 1)
            end

            -- Block 2 (center): Winner or Podium Human(s)
            if rt.msg_step >= 2 and blocks[2] and m2 then
                draw_msg_block(y2_top, m2, blocks[2].line1, blocks[2].col1, blocks[2].line2, blocks[2].col2, 2)
            end

            -- Subsequent blocks (stacked below center, each appearing as its own sequential timed step)
            local next_y = y2_top + (m2 and m2.box_h or 0) + block_gap
            for i = 3, #blocks do
                if rt.msg_step >= i and measured[i] then
                    draw_msg_block(next_y, measured[i], blocks[i].line1, blocks[i].col1, blocks[i].line2, blocks[i].col2, i)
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
            draw_msg_block(top_y, m, row1, col1, row2, col2, 1)
        end
        draw_podium_skip_hint(sw, sh)
        return
    end

    -- Stage 11: Full-screen Single-Column Final Championship Standings over live PODIUM
    if p == "FINAL_STANDINGS" then
        draw_podium_final_standings(dt, sw, sh, tr, tg, tb, rt)
        if rt.csv_modal then
            UI.draw_podium_csv_modal(dt, sw, sh, tr, tg, tb, rt)
        end
        return
    end

    -- Stage 12: Full-screen 2D-Scrollable All-Cars & All-Races Summary over live PODIUM
    if p == "FINAL_RACE_SUMMARY" then
        UI.draw_podium_race_summary(dt, sw, sh, tr, tg, tb, rt)
        if rt.csv_modal then
            UI.draw_podium_csv_modal(dt, sw, sh, tr, tg, tb, rt)
        end
    end
end

function UI.draw_stage_transition_fade(dt)
    if App.fade_source == "prestart" then
        UI.draw_prestart_settings(dt)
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

-- Safe SDL2 keycode-to-character mapper for Pre-Save text fields (ignores car-driving actions)
MenuFlow.SHIFT_CHAR_MAP = {
    ["1"] = "!", ["2"] = "@", ["3"] = "#", ["4"] = "$", ["5"] = "%",
    ["6"] = "^", ["7"] = "&", ["8"] = "*", ["9"] = "(", ["0"] = ")",
    ["-"] = "_", ["="] = "+", ["["] = "{", ["]"] = "}", [";"] = ":",
    [","] = "<", ["."] = ">", ["/"] = "?",
}

function MenuFlow.is_fast_step_held()
    if ml.is_key_down and (ml.is_key_down(KEY.LSHIFT) or ml.is_key_down(KEY.RSHIFT)) then
        return true
    end
    if last_input_mode == "gamepad" then
        if ml.is_action_key_down and ml.is_action_key_down("ACCELERATE", 0) then
            return true
        end
        if ml.is_key_down and (ml.is_key_down(PAD.RB) or ml.is_key_down(PAD.LB)) then
            return true
        end
    end
    return false
end

function MenuFlow.sdl_key_to_char(key, is_filename)
    if type(key) ~= "number" or key < 32 or key > 126 then
        return nil
    end
    local shift = ml.is_key_down and (ml.is_key_down(KEY.LSHIFT) or ml.is_key_down(KEY.RSHIFT)) or false
    local ch
    if key >= 97 and key <= 122 then
        ch = shift and string.char(key - 32) or string.char(key)
    else
        local base = string.char(key)
        ch = (shift and MenuFlow.SHIFT_CHAR_MAP[base]) or base
    end

    if is_filename then
        if ch == " " then return "_" end
        if ch:match("^[A-Za-z0-9_%-]$") then
            return string.lower(ch)
        end
        return nil
    else
        if ch == '"' then return nil end
        return ch
    end
end

function MenuFlow.open_save_cup_form()
    local cup = App.cup_data
    local pcount = math.max(1, tonumber(App.player_count) or 1)
    local total_cars = clamp(pcount + (App.opt_cpu_count or 0), 1, MAX_TOTAL_CARS)

    local effective_plain = select(1, UI.get_effective_cup_title())
    local base_name = (cup and (cup.base_name or cup.name)) or "Custom Cup"
    local default_name = CupParser.is_vanilla_cup(cup) and effective_plain or base_name
    local default_file = CupParser.name_to_filename(default_name)

    local default_diff   = (cup and cup.cup_difficulty ~= nil) and clamp(cup.cup_difficulty, 0, 4) or 0
    local default_obt    = (cup and cup.obtain ~= nil) and clamp(cup.obtain, -1, 4) or 0
    local default_try    = (cup and cup.num_tries ~= nil) and clamp(cup.num_tries, -1, 100) or -1
    local default_qual   = (cup and cup.qualify_pos ~= nil) and clamp(cup.qualify_pos, 1, total_cars) or total_cars
    local default_unlock = (cup and cup.unlock_pos ~= nil) and clamp(cup.unlock_pos, 1, total_cars) or total_cars

    -- Always default Save Type to 'mod_custom' (Mod custom cup save); start cursor on Row 1 (Save Type)
    App.prestart_save_form = {
        cursor          = 1,
        save_type       = "mod_custom",
        cup_name        = default_name,
        file_name       = default_file,
        file_edited     = false,
        difficulty      = default_diff,
        obtain          = default_obt,
        num_tries       = default_try,
        mod_num_tries   = default_try,
        qualify_pos     = default_qual,
        mod_qualify_pos = default_qual,
        unlock_pos      = default_unlock,
        mod_unlock_pos  = default_unlock,
    }
    App.prestart_save_overwrite = nil
    App.prestart_mode = "SAVE_CUP_FORM"
end

function MenuFlow.commit_save_cup_form()
    local form = App.prestart_save_form
    local cup = App.cup_data
    if not form or not cup then return end

    local is_orig = (form.save_type == "original")
    local ok, _, meta
    if is_orig then
        ok, _, meta = CupParser.export_original_cup(form, App)
    else
        ok, _, meta = CupParser.export_mod_custom_cup(form, App)
    end

    if not ok or not meta then
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        if ml.announce then
            local ext = is_orig and ".txt" or ".modcup"
            ml.announce(Locale.t("save_failed_msg", tostring(form.file_name or "") .. ext), 3.5)
        end
        App.prestart_save_overwrite = nil
        App.prestart_mode = "SAVE_CUP_FORM"
        return
    end

    -- Bake forced laps into every stage and reset Laps override back to Cup Default (Per Stage)
    if meta.forced_laps then
        for _, st in ipairs(cup.stages or {}) do
            st.laps = meta.forced_laps
        end
        App.opt_laps_override = 0
    end

    cup.name            = meta.name
    cup.base_name       = meta.name
    cup.folder          = meta.file_stem
    cup.source_path     = meta.full_path
    cup.game_mode       = meta.game_mode or GameModes.DEFAULT
    cup.cup_difficulty  = meta.difficulty
    cup.obtain          = meta.obtain
    cup.num_tries       = meta.num_tries
    cup.qualify_pos     = meta.qualify_pos
    cup.unlock_pos      = meta.unlock_pos
    cup.num_cars        = meta.num_cars
    cup.points          = meta.points
    cup.classes         = meta.classes
    cup.original_stages = CupParser.clone_stages(cup.stages)
    CupParser.recompute_special_dir(cup)
    CupParser.recompute_missing_state(cup)

    if meta.save_type == "mod_custom" then
        cup.source                  = "mod_custom"
        cup.catalog                 = "mod_custom"
        cup.cup_key                 = "mod_custom:" .. string.lower(meta.file_stem)
        cup.is_modcup               = true
        cup.point_system_mode       = meta.point_system_mode
        cup.custom_points_name      = meta.custom_points_name
        cup.player_class_mode       = meta.player_class_mode
        cup.custom_player_class_def = meta.custom_player_class_def
        cup.player_class_forced_any = false
        cup.player_class_forced_cr  = false
        cup.cpu_class_mode          = meta.cpu_class_mode
        cup.custom_cpu_class_def    = meta.custom_cpu_class_def
        cup.cpu_car_pool            = meta.cpu_car_pool
        cup.cpu_custom_skins        = meta.cpu_custom_skins
        cup.pickups                 = meta.pickups
        -- Re-apply full .modcup baseline so all 8 rules match the saved file (all Gold, clears (CR)/(MOD))
        MenuFlow.apply_cup_baseline_to_prestart(cup, false)
    else
        -- Original RVGL .txt saved to mod_cups/:
        -- Keep active session's Pickups / Pool / Skins so nothing silently flips before racing,
        -- while syncing cup.baseline to what the .txt file actually stores.
        local keep_pickups = App.opt_pickups
        local keep_pool    = App.opt_allow_custom
        local keep_skins   = App.opt_cpu_custom_skins

        cup.source                  = "mod_base"
        cup.catalog                 = "mod_base"
        cup.cup_key                 = "mod_base:" .. string.lower(meta.file_stem)
        cup.is_modcup               = false
        cup.pickups                 = true
        cup.point_system_mode       = nil
        cup.custom_points_name      = nil
        cup.player_class_mode       = "ANY_CAR"
        cup.custom_player_class_def = nil
        cup.player_class_forced_any = false
        cup.player_class_forced_cr  = false
        cup.cpu_class_mode          = nil
        cup.custom_cpu_class_def    = nil
        MenuFlow.apply_cup_baseline_to_prestart(cup, false)

        App.opt_pickups          = keep_pickups
        App.opt_allow_custom     = keep_pool
        App.opt_cpu_custom_skins = keep_skins
    end

    App.cup_source                  = cup.source
    App.cup_last_key                = cup.cup_key
    App.prestart_save_form          = nil
    App.prestart_save_overwrite     = nil
    App.prestart_save_block_reasons = nil
    App.prestart_save_success       = {
        cup_name  = meta.name,
        file_path = meta.full_path,
        timer     = 5.0,
    }
    App.prestart_mode               = "SAVE_SUCCESS"
    App.input_unlock_time           = ml.time_now() + 0.18

    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
end

function MenuFlow.handle_save_cup_key(key, action)
    local mode = App.prestart_mode

    -- 0. 5-second post-save confirmation box (skip immediately on Enter / Esc / Pad)
    if mode == "SAVE_SUCCESS" then
        if is_accept_input(key, action) or is_back_input(key, action) then
            App.prestart_save_success = nil
            App.prestart_mode = "RIGHT_MENU"
            App.input_unlock_time = ml.time_now() + 0.18
            ml.play_2d_sound(SFX.CONFIRM, 85, 44100)
        end
        return
    end

    -- A. Blocked reasons info popup (SAVE_BLOCKED | START_BLOCKED)
    if mode == "SAVE_BLOCKED" or mode == "START_BLOCKED" then
        if is_accept_input(key, action) or is_back_input(key, action) then
            App.prestart_save_block_reasons = nil
            App.prestart_mode = "RIGHT_MENU"
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        end
        return
    end

    -- B. Overwrite confirmation Yes/No modal
    if mode == "SAVE_CONFIRM_OVERWRITE" then
        local ov = App.prestart_save_overwrite
        if not ov then
            App.prestart_mode = "SAVE_CUP_FORM"
            return
        end
        if is_back_input(key, action) then
            App.prestart_save_overwrite = nil
            App.prestart_mode = "SAVE_CUP_FORM"
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        if is_left_input(key, action) or is_right_input(key, action)
            or is_up_input(key, action) or is_down_input(key, action) then
            ov.choice = (ov.choice == 1) and 2 or 1
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end
        if is_accept_input(key, action) then
            if ov.choice == 1 then
                MenuFlow.commit_save_cup_form()
            else
                App.prestart_save_overwrite = nil
                App.prestart_mode = "SAVE_CUP_FORM"
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            end
        end
        return
    end

    -- C. Pre-Save Form modal (9 rows: 1 Save Type, 2-3 text input, 4 Difficulty, 5-8 Progression/Qualification, 9 Save button)
    local form = App.prestart_save_form
    if not form then
        App.prestart_mode = "RIGHT_MENU"
        return
    end

    local is_orig = (form.save_type == "original")
    local SAVE_FORM_ROWS = 9
    local function step_row(cur, delta)
        return ((cur - 1 + delta) % SAVE_FORM_ROWS) + 1
    end
    if form.cursor < 1 or form.cursor > SAVE_FORM_ROWS then
        form.cursor = 1
    end

    local on_text_row = (form.cursor == 2 or form.cursor == 3)
    local raw_back    = (key == KEY.ESCAPE or key == PAD.B or key == PAD.BACK or key == PAD.START)
    local raw_up      = (key == KEY.UP or key == PAD.DPAD_UP)
    local raw_down    = (key == KEY.DOWN or key == PAD.DPAD_DOWN)
    local raw_accept  = (key == KEY.RETURN or key == KEY.KP_ENTER or key == PAD.A)

    -- Back / Cancel
    if (on_text_row and raw_back) or ((not on_text_row) and is_back_input(key, action)) then
        App.prestart_save_form = nil
        App.prestart_mode      = "RIGHT_MENU"
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        return
    end

    -- Up / Down row navigation across all 9 rows
    if (on_text_row and raw_up) or ((not on_text_row) and is_up_input(key, action)) then
        form.cursor = step_row(form.cursor, -1)
        ml.play_2d_sound(SFX.NAV, 100)
        return
    end
    if (on_text_row and raw_down) or ((not on_text_row) and is_down_input(key, action)) then
        form.cursor = step_row(form.cursor, 1)
        ml.play_2d_sound(SFX.NAV, 100)
        return
    end

    -- Keyboard typing on Row 2 (Cup Name) & Row 3 (Cup File Name)
    if on_text_row then
        if key == KEY.BACKSPACE or key == KEY.DELETE then
            if form.cursor == 2 then
                local cur = form.cup_name or ""
                if #cur > 0 then
                    form.cup_name = cur:sub(1, #cur - 1)
                    if not form.file_edited then
                        form.file_name = CupParser.name_to_filename(form.cup_name)
                    end
                    ml.play_2d_sound(SFX.NAV, 70)
                end
            else
                local cur = form.file_name or ""
                if #cur > 0 then
                    form.file_name   = cur:sub(1, #cur - 1)
                    form.file_edited = true
                    ml.play_2d_sound(SFX.NAV, 70)
                end
            end
            return
        end

        if raw_accept then
            form.cursor = step_row(form.cursor, 1)
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end

        local ch = MenuFlow.sdl_key_to_char(key, form.cursor == 3)
        if ch then
            if form.cursor == 2 then
                local cur = form.cup_name or ""
                if #cur < 48 then
                    form.cup_name = cur .. ch
                    if not form.file_edited then
                        form.file_name = CupParser.name_to_filename(form.cup_name)
                    end
                    ml.play_2d_sound(SFX.NAV, 60)
                end
            else
                local cur = form.file_name or ""
                if #cur < 48 then
                    form.file_name   = cur .. ch
                    form.file_edited = true
                    ml.play_2d_sound(SFX.NAV, 60)
                end
            end
        end
        return
    end

    -- Left / Right value cycling on Row 1 (Save Type), Row 4 (Difficulty), Rows 5..8 (Obtain, Tries, QualifyPos, UnlockPos)
    local dir = 0
    if is_left_input(key, action) then dir = -1
    elseif is_right_input(key, action) then dir = 1 end
    if dir ~= 0 then
        local c = form.cursor
        local pcount = math.max(1, tonumber(App.player_count) or 1)
        local total_cars = clamp(pcount + (App.opt_cpu_count or 0), 1, MAX_TOTAL_CARS)
        local step = (last_input_mode == "keyboard" and ml.is_key_down and (ml.is_key_down(KEY.LSHIFT) or ml.is_key_down(KEY.RSHIFT))) and 5 or 1

        if c == 1 then
            if is_orig then
                -- Switching Original (.txt) -> Mod Custom (.modcup): restore uncapped NumTries, QualifyPos & UnlockPos
                form.save_type   = "mod_custom"
                form.num_tries   = clamp((form.mod_num_tries ~= nil) and form.mod_num_tries or (form.num_tries or -1), -1, 100)
                form.qualify_pos = clamp(form.mod_qualify_pos or form.qualify_pos or total_cars, 1, total_cars)
                form.unlock_pos  = clamp(form.mod_unlock_pos or form.unlock_pos or total_cars, 1, total_cars)
            else
                -- Switching Mod Custom (.modcup) -> Original (.txt): snapshot uncapped values & clamp to classic .txt limits
                form.mod_num_tries   = form.num_tries
                form.mod_qualify_pos = form.qualify_pos
                form.mod_unlock_pos  = form.unlock_pos
                form.save_type       = "original"
                local cur_t          = (form.num_tries ~= nil) and form.num_tries or -1
                form.num_tries       = (cur_t < 0) and 3 or clamp(cur_t, 0, 100)
                local max_orig_pos   = math.min(3, total_cars)
                form.qualify_pos     = clamp(form.qualify_pos or max_orig_pos, 1, max_orig_pos)
                form.unlock_pos      = clamp(form.unlock_pos or max_orig_pos, 1, max_orig_pos)
            end
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 4 then
            form.difficulty = (form.difficulty + dir) % 5
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 5 then
            local opts = CupParser.OBTAIN_OPTIONS
            local pos = 2
            for i = 1, #opts do
                if opts[i].id == form.obtain then pos = i; break end
            end
            local next_pos = ((pos - 1 + dir) % #opts) + 1
            form.obtain = opts[next_pos].id
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 6 then
            local min_t = is_orig and 0 or -1
            local cur_t = (form.num_tries ~= nil) and form.num_tries or (is_orig and 3 or -1)
            local next_t = clamp(cur_t + dir * step, min_t, 100)
            if next_t ~= form.num_tries then
                form.num_tries     = next_t
                form.mod_num_tries = next_t
                ml.play_2d_sound(SFX.NAV, 100)
            end
        elseif c == 7 then
            local max_q = is_orig and math.min(3, total_cars) or total_cars
            local next_q = clamp((form.qualify_pos or max_q) + dir * step, 1, max_q)
            if next_q ~= form.qualify_pos then
                form.qualify_pos     = next_q
                form.mod_qualify_pos = next_q
                ml.play_2d_sound(SFX.NAV, 100)
            end
        elseif c == 8 then
            local max_u = is_orig and math.min(3, total_cars) or total_cars
            local next_u = clamp((form.unlock_pos or max_u) + dir * step, 1, max_u)
            if next_u ~= form.unlock_pos then
                form.unlock_pos     = next_u
                form.mod_unlock_pos = next_u
                ml.play_2d_sound(SFX.NAV, 100)
            end
        end
        return
    end

    -- Accept on non-text rows (1, 4, 5..9)
    if is_accept_input(key, action) then
        if form.cursor < SAVE_FORM_ROWS then
            form.cursor = step_row(form.cursor, 1)
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end

        -- Row 9: Save Cup to the file
        local err = UI.get_save_form_lock_error(form)
        if err then
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end

        local dup_scope, dup_name, dup_file = CupParser.find_duplicate(form.cup_name, form.file_name, form.save_type)
        if dup_scope then
            App.prestart_save_overwrite = {
                choice       = 2, -- Default "No" for safety
                scope        = dup_scope,
                save_type    = form.save_type,
                cup_name     = trim(form.cup_name),
                file_name    = trim(form.file_name),
                matched_name = dup_name,
                matched_file = dup_file,
            }
            App.prestart_mode = "SAVE_CONFIRM_OVERWRITE"
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        else
            MenuFlow.commit_save_cup_form()
        end
    end
end

local function handle_prestart_key(key, action)
    if UI.is_anim_blocking("PRE_START_SETTINGS") then return end
    if ml.time_now() < App.input_unlock_time then return end

    local cup = App.cup_data
    local stages = (cup and cup.stages) or {}
    local mode = App.prestart_mode or "RIGHT_MENU"

    -- ----------------------------------------------------------------------------------------------------
    -- 0. CUP SAVING & START-BLOCKED MODALS (SAVE_BLOCKED | START_BLOCKED | SAVE_CUP_FORM | SAVE_CONFIRM_OVERWRITE)
    -- ----------------------------------------------------------------------------------------------------
    if mode == "SAVE_BLOCKED" or mode == "START_BLOCKED" or mode == "SAVE_CUP_FORM" or mode == "SAVE_CONFIRM_OVERWRITE" or mode == "SAVE_SUCCESS" then
        MenuFlow.handle_save_cup_key(key, action)
        return
    end

    -- ----------------------------------------------------------------------------------------------------
    -- 1. CONFIRM RESET YES/NO MODAL
    -- ----------------------------------------------------------------------------------------------------
    if mode == "CONFIRM_RESET" then
        if is_back_input(key, action) then
            App.prestart_mode = "RIGHT_MENU"
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        if is_left_input(key, action) or is_right_input(key, action)
            or is_up_input(key, action) or is_down_input(key, action) then
            App.prestart_reset_choice = (App.prestart_reset_choice == 1) and 2 or 1
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end
        if is_accept_input(key, action) then
            if App.prestart_reset_choice == 1 then
                if cup and cup.original_stages then
                    cup.stages = CupParser.clone_stages(cup.original_stages)
                    CupParser.recompute_special_dir(cup)
                    CupParser.recompute_missing_state(cup)
                end
                MenuFlow.apply_cup_baseline_to_prestart(cup, false)
                App.prestart_track_cursor = 1
                App.prestart_track_scroll = 0
                App.prestart_editor       = nil
                App.prestart_mode         = "RIGHT_MENU"
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
                log_info("Reset CUP tracks and Pre-Start settings to Cup defaults")
            else
                App.prestart_mode = "RIGHT_MENU"
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            end
        end
        return
    end

    -- ----------------------------------------------------------------------------------------------------
    -- 2. MOVE MAP MODE (live in-place track reordering on Left Panel)
    -- ----------------------------------------------------------------------------------------------------
    if mode == "MOVE_MAP" then
        local ed = App.prestart_editor
        if not ed or not cup then
            App.prestart_editor = nil
            App.prestart_mode   = "LEFT_TRACKS"
            return
        end
        if is_back_input(key, action) then
            cup.stages = CupParser.clone_stages(ed.orig_stages)
            CupParser.recompute_special_dir(cup)
            App.prestart_track_cursor = clamp(ed.orig_idx or 1, 1, math.max(1, #cup.stages))
            App.prestart_editor       = nil
            App.prestart_mode         = "TRACK_ACTION_MENU"
            UI.ensure_prestart_track_visible(App.prestart_track_cursor)
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        local idx = clamp(App.prestart_track_cursor or 1, 1, math.max(1, #stages))
        if is_up_input(key, action) then
            if idx > 1 then
                stages[idx], stages[idx - 1] = stages[idx - 1], stages[idx]
                App.prestart_track_cursor = idx - 1
                UI.ensure_prestart_track_visible(App.prestart_track_cursor)
                ml.play_2d_sound(SFX.NAV, 100)
            end
            return
        end
        if is_down_input(key, action) then
            if idx < #stages then
                stages[idx], stages[idx + 1] = stages[idx + 1], stages[idx]
                App.prestart_track_cursor = idx + 1
                UI.ensure_prestart_track_visible(App.prestart_track_cursor)
                ml.play_2d_sound(SFX.NAV, 100)
            end
            return
        end
        if is_accept_input(key, action) then
            App.prestart_editor = nil
            App.prestart_mode   = "LEFT_TRACKS"
            UI.ensure_prestart_track_visible(App.prestart_track_cursor)
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        end
        return
    end

    -- ----------------------------------------------------------------------------------------------------
    -- 3. EDIT LAPS MODAL
    -- ----------------------------------------------------------------------------------------------------
    if mode == "EDIT_LAPS" then
        local ed = App.prestart_editor
        if not ed or not cup then
            App.prestart_editor = nil
            App.prestart_mode   = "LEFT_TRACKS"
            return
        end
        if is_back_input(key, action) then
            App.prestart_editor = nil
            App.prestart_mode   = "TRACK_ACTION_MENU"
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        local dir = 0
        if is_left_input(key, action) then dir = -1
        elseif is_right_input(key, action) then dir = 1 end
        if dir ~= 0 then
            local step = MenuFlow.is_fast_step_held() and 5 or 1
            local next_laps = clamp((ed.laps or 3) + dir * step, 1, MAX_LAPS_OVERRIDE)
            if next_laps ~= ed.laps then
                ed.laps = next_laps
                ml.play_2d_sound(SFX.NAV, 100)
            end
            return
        end
        if is_accept_input(key, action) then
            local st = stages[ed.stage_idx]
            if st then
                st.laps = clamp(ed.laps or 3, 1, MAX_LAPS_OVERRIDE)
            end
            App.prestart_editor = nil
            App.prestart_mode   = "LEFT_TRACKS"
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
        end
        return
    end

    -- ----------------------------------------------------------------------------------------------------
    -- 4. EDIT MAP / ADD NEW TRACK MODAL (with live multi-word track filter matching Cup Selector rules)
    -- ----------------------------------------------------------------------------------------------------
    if mode == "EDIT_MAP" then
        local ed = App.prestart_editor
        if not ed or not ed.all_catalog or #ed.all_catalog == 0 or not cup then
            App.prestart_editor = nil
            App.prestart_mode   = "LEFT_TRACKS"
            return
        end

        -- Raw navigation / control keys so typing letters (W/A/S/D/Space) NEVER hijacks menu actions
        local raw_back   = (key == KEY.ESCAPE or key == PAD.B or key == PAD.BACK or key == PAD.START)
        local raw_left   = (key == KEY.LEFT or key == PAD.DPAD_LEFT)
        local raw_right  = (key == KEY.RIGHT or key == PAD.DPAD_RIGHT)
        local raw_up     = (key == KEY.UP or key == PAD.DPAD_UP)
        local raw_down   = (key == KEY.DOWN or key == PAD.DPAD_DOWN)
        local raw_accept = (key == KEY.RETURN or key == KEY.KP_ENTER or key == PAD.A)

        -- 1. Esc / B -> first clears active search filter; second (when empty) closes modal
        if raw_back then
            if (ed.search_text or "") ~= "" then
                ed.search_text = ""
                MenuFlow.rebuild_edit_map_filtered(ed, ed.last_level_id)
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                return
            end
            local was_add = (ed.add_new == true)
            App.prestart_editor = nil
            App.prestart_mode   = was_add and "LEFT_TRACKS" or "TRACK_ACTION_MENU"
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end

        -- 2. Backspace / Delete -> remove last character from track filter
        if key == KEY.BACKSPACE or key == KEY.DELETE then
            local cur = ed.search_text or ""
            if #cur > 0 then
                ed.search_text = cur:sub(1, #cur - 1)
                local cnt = MenuFlow.rebuild_edit_map_filtered(ed, nil)
                if cnt == 0 then
                    MenuFlow.play_boxslide_sfx()
                else
                    ml.play_2d_sound(SFX.NAV, 75)
                end
            end
            return
        end

        local list  = ed.catalog or {}
        local total = #list

        -- 2b. TAB / Gamepad Y (or Space when filter is empty) -> pick random track from matched list
        if key == KEY.TAB or key == PAD.Y or (key == KEY.SPACE and (ed.search_text or "") == "") then
            if total <= 1 then
                MenuFlow.play_boxslide_sfx()
            else
                local pick = math.random(1, total - 1)
                if pick >= ed.cat_idx then
                    pick = pick + 1
                end
                ed.cat_idx = pick
                local cur_entry = list[ed.cat_idx]
                if cur_entry then
                    ed.last_level_id = cur_entry.level_id
                    if not CupParser.can_level_reverse(cur_entry) then
                        ed.reversed = false
                    end
                end
                UI.play_track_switch_sfx()
            end
            return
        end

        -- 3. Left / Right -> browse matched tracks (LShift +/-10; plays boxslide.wav when 0 matches)
        local dir = 0
        if raw_left then dir = -1
        elseif raw_right then dir = 1 end
        if dir ~= 0 then
            if total == 0 then
                MenuFlow.play_boxslide_sfx()
            elseif total > 1 then
                local step = (last_input_mode == "keyboard" and ml.is_key_down and ml.is_key_down(KEY.LSHIFT)) and 10 or 1
                ed.cat_idx = ((ed.cat_idx - 1 + dir * step) % total) + 1
                local cur_entry = list[ed.cat_idx]
                if cur_entry then
                    ed.last_level_id = cur_entry.level_id
                    if not CupParser.can_level_reverse(cur_entry) then
                        ed.reversed = false
                    end
                end
                UI.play_track_switch_sfx()
            end
            return
        end

        -- 4. Up / Down -> toggle Mirrored / Reversed (plays boxslide.wav when 0 matches)
        if raw_up then
            if total == 0 then
                MenuFlow.play_boxslide_sfx()
                return
            end
            ed.mirrored = not ed.mirrored
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end
        if raw_down then
            if total == 0 then
                MenuFlow.play_boxslide_sfx()
                return
            end
            if CupParser.can_level_reverse(list[ed.cat_idx]) then
                ed.reversed = not ed.reversed
                ml.play_2d_sound(SFX.NAV, 100)
            else
                ed.reversed = false
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            end
            return
        end

        -- 5. Enter / A -> accept highlighted track (plays boxslide.wav when 0 matches)
        if raw_accept then
            local entry = list[ed.cat_idx]
            if not entry then
                MenuFlow.play_boxslide_sfx()
                return
            end
            local allow_rev = CupParser.can_level_reverse(entry) and (ed.reversed == true)
            if ed.add_new then
                if #stages < MAX_CUP_STAGES then
                    local def_laps = (entry.level_type == 4) and 1 or 3
                    stages[#stages + 1] = {
                        level_id = entry.level_id,
                        name     = entry.name,
                        folder   = entry.folder,
                        laps     = def_laps,
                        mirrored = (ed.mirrored == true),
                        reversed = allow_rev,
                        missing  = false,
                    }
                    App.prestart_track_cursor = #stages + 1
                end
            else
                local st = stages[ed.stage_idx]
                if st then
                    st.level_id = entry.level_id
                    st.name     = entry.name
                    st.folder   = entry.folder
                    st.mirrored = (ed.mirrored == true)
                    st.reversed = allow_rev
                    st.missing  = false
                    App.prestart_track_cursor = ed.stage_idx
                end
            end
            CupParser.recompute_special_dir(cup)
            CupParser.recompute_missing_state(cup)
            App.prestart_editor = nil
            App.prestart_mode   = "LEFT_TRACKS"
            UI.ensure_prestart_track_visible(App.prestart_track_cursor)
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            return
        end

        -- 6. Keyboard typing -> live multi-word filter on Track Name
        local ch = MenuFlow.sdl_key_to_char(key, false)
        if ch then
            local cur = ed.search_text or ""
            if #cur < 36 then
                if cur == "" and ch == " " then return end
                ed.search_text = cur .. ch
                local cnt = MenuFlow.rebuild_edit_map_filtered(ed, nil)
                if cnt == 0 then
                    MenuFlow.play_boxslide_sfx()
                else
                    ml.play_2d_sound(SFX.NAV, 65)
                end
            else
                MenuFlow.play_boxslide_sfx()
            end
        end
        return
    end

    -- ----------------------------------------------------------------------------------------------------
    -- 5. TRACK ACTION SUBMENU (Change map | Change laps | Move map | Duplicate map | Remove map)
    -- ----------------------------------------------------------------------------------------------------
    if mode == "TRACK_ACTION_MENU" then
        if is_back_input(key, action) then
            App.prestart_mode = "LEFT_TRACKS"
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        if is_up_input(key, action) then
            App.prestart_action_idx = ((App.prestart_action_idx - 2) % 5) + 1
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end
        if is_down_input(key, action) then
            App.prestart_action_idx = (App.prestart_action_idx % 5) + 1
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end
        if is_accept_input(key, action) then
            if not cup or #stages == 0 then
                App.prestart_mode = "LEFT_TRACKS"
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                return
            end
            local idx = clamp(App.prestart_track_cursor or 1, 1, #stages)
            local st = stages[idx]
            local opt = App.prestart_action_idx

            if opt == 1 then
                -- Change map
                local catalog = CupParser.get_selectable_tracks()
                if #catalog == 0 then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    return
                end
                local cat_idx = 1
                for i = 1, #catalog do
                    if catalog[i].level_id == st.level_id then
                        cat_idx = i
                        break
                    end
                end
                local init_rev = (st.reversed == true) and CupParser.can_level_reverse(catalog[cat_idx])
                App.prestart_editor = {
                    add_new       = false,
                    stage_idx     = idx,
                    all_catalog   = catalog,
                    catalog       = catalog,
                    cat_idx       = cat_idx,
                    last_level_id = catalog[cat_idx] and catalog[cat_idx].level_id or nil,
                    search_text   = "",
                    mirrored      = (st.mirrored == true),
                    reversed      = init_rev,
                }
                App.prestart_mode = "EDIT_MAP"
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            elseif opt == 2 then
                -- Change laps (locked when global Laps override is active)
                if (App.opt_laps_override or 0) > 0 then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    return
                end
                App.prestart_editor = {
                    stage_idx  = idx,
                    stage_name = st.name,
                    laps       = clamp(st.laps or 3, 1, MAX_LAPS_OVERRIDE),
                }
                App.prestart_mode = "EDIT_LAPS"
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            elseif opt == 3 then
                -- Move map (locked when only 1 track remains)
                if #stages <= 1 then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    return
                end
                App.prestart_editor = {
                    orig_stages = CupParser.clone_stages(stages),
                    orig_idx    = idx,
                }
                App.prestart_mode = "MOVE_MAP"
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            elseif opt == 4 then
                -- Duplicate map (locked on missing tracks or when MAX_CUP_STAGES is reached)
                if CupParser.is_stage_missing(st) or #stages >= MAX_CUP_STAGES then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    return
                end
                local dup_stage = {
                    level_id = st.level_id,
                    name     = st.name,
                    folder   = st.folder,
                    laps     = st.laps,
                    mirrored = (st.mirrored == true),
                    reversed = (st.reversed == true),
                    missing  = false,
                }
                local new_idx = idx + 1
                table.insert(stages, new_idx, dup_stage)
                CupParser.recompute_special_dir(cup)
                CupParser.recompute_missing_state(cup)
                App.prestart_track_cursor = new_idx
                App.prestart_mode         = "LEFT_TRACKS"
                UI.ensure_prestart_track_visible(App.prestart_track_cursor)
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            elseif opt == 5 then
                -- Remove map (locked when last remaining track)
                if #stages <= 1 then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    return
                end
                table.remove(stages, idx)
                CupParser.recompute_special_dir(cup)
                CupParser.recompute_missing_state(cup)
                App.prestart_track_cursor = clamp(idx, 1, #stages)
                App.prestart_mode         = "LEFT_TRACKS"
                UI.ensure_prestart_track_visible(App.prestart_track_cursor)
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            end
        end
        return
    end

    -- ----------------------------------------------------------------------------------------------------
    -- 6. LEFT TRACK MANAGEMENT MODE (track list + "+ Add new track")
    -- ----------------------------------------------------------------------------------------------------
    if mode == "LEFT_TRACKS" then
        local total_rows = #stages + 1
        if is_back_input(key, action) then
            App.prestart_mode       = "RIGHT_MENU"
            App.prestart_cursor     = 9
            App.prestart_action_col = 1
            UI.ensure_prestart_track_visible(nil) -- clamp scroll without "+ Add new track" row
            ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            return
        end
        if is_up_input(key, action) then
            App.prestart_track_cursor = ((App.prestart_track_cursor - 2) % total_rows) + 1
            UI.ensure_prestart_track_visible(App.prestart_track_cursor)
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end
        if is_down_input(key, action) then
            App.prestart_track_cursor = (App.prestart_track_cursor % total_rows) + 1
            UI.ensure_prestart_track_visible(App.prestart_track_cursor)
            ml.play_2d_sound(SFX.NAV, 100)
            return
        end
        if (key == KEY.TAB or key == PAD.Y) and App.prestart_track_cursor == total_rows then
            -- Randomize all Cup tracks (only when "+ Add new track / Randomize all tracks" row is focused)
            local catalog = CupParser.get_selectable_tracks()
            if not cup or #stages == 0 or #catalog == 0 then
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                return
            end
            -- Build a shuffled copy of the catalog so tracks stay unique unless #stages > #catalog
            local pool = {}
            local function refill_pool()
                for i = 1, #catalog do
                    pool[i] = catalog[i]
                end
                for i = #pool, 2, -1 do
                    local j = math.random(1, i)
                    pool[i], pool[j] = pool[j], pool[i]
                end
            end
            refill_pool()
            local pool_pos = 1
            for i = 1, #stages do
                if pool_pos > #pool then
                    refill_pool()
                    pool_pos = 1
                end
                local entry = pool[pool_pos]
                pool_pos = pool_pos + 1
                local st = stages[i]
                local can_rev = CupParser.can_level_reverse(entry)
                st.level_id = entry.level_id
                st.name     = entry.name
                st.folder   = entry.folder
                st.laps     = (entry.level_type == 4) and 1 or (st.laps or 3)
                st.mirrored = (math.random(0, 1) == 1)
                st.reversed = can_rev and (math.random(0, 1) == 1) or false
                st.missing  = false
            end
            CupParser.recompute_special_dir(cup)
            CupParser.recompute_missing_state(cup)
            UI.play_track_switch_sfx()
            return
        end
        if is_accept_input(key, action) then
            if App.prestart_track_cursor <= #stages then
                App.prestart_action_idx = 1
                App.prestart_mode       = "TRACK_ACTION_MENU"
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            else
                -- "+ Add new track" -> directly enters EDIT_MAP in add_new mode
                if #stages >= MAX_CUP_STAGES then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    return
                end
                local catalog = CupParser.get_selectable_tracks()
                if #catalog == 0 then
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                    return
                end
                local cat_idx = 1
                local last_st = stages[#stages]
                if last_st then
                    for i = 1, #catalog do
                        if catalog[i].level_id == last_st.level_id then
                            cat_idx = i
                            break
                        end
                    end
                end
                App.prestart_editor = {
                    add_new       = true,
                    stage_idx     = nil,
                    all_catalog   = catalog,
                    catalog       = catalog,
                    cat_idx       = cat_idx,
                    last_level_id = catalog[cat_idx] and catalog[cat_idx].level_id or nil,
                    search_text   = "",
                    mirrored      = false,
                    reversed      = false,
                }
                App.prestart_mode = "EDIT_MAP"
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            end
        end
        return
    end

    -- ----------------------------------------------------------------------------------------------------
    -- 7. RIGHT MENU MODE (Championship Rules, 3 Action Buttons, START CHAMPIONSHIP)
    -- ----------------------------------------------------------------------------------------------------
    if is_back_input(key, action) then
        ml.play_2d_sound(SFX.CANCEL, 100, 44100)
        -- Both Single Player and Split-Screen: return directly to GUI 5 (Car Selection) for the last player
        -- so players step back in exact reverse order (P_N Car -> P_N Name -> ... -> P1 Car -> P1 Name -> GUI 3 -> Cup Select)
        -- while keeping Pre-Start edits intact until returning to Cup Selection.
        SettingsBackup.set_track_sfx_muted(true)
        UI.start_slide_out("PRE_START_SETTINGS", function()
            schedule_menu_transition(15, function()
                ml.set_game_mode(App.get_race_game_mode())
                App.state                      = "SELECT_CARS"
                App.setup_player_idx           = App.player_count
                App.cars_advancing_next_player = false
                App.gui5_opened_from_lua       = true
                App.gui4_opened_from_lua       = false
                App.expecting_native_gui       = nil
                App.expecting_native_since     = nil
                App.expecting_recovery_sent    = false
                App.car_search_active_until    = nil
                App.native_gui_seen_open       = false
                App.native_gui_entered_at      = ml.time_now()
                App.native_gui_missing_since   = nil
                App.gui5_entered_at            = nil
                App.gui5_locks_applied         = false
                ml.enable_random_cars(false)
                ml.open_gui(5)
                log_info(string.format("Returned from PRE_START_SETTINGS to GUI 5 (P%d/%d, mode=%d)",
                    App.setup_player_idx, App.player_count, App.get_race_game_mode()))
            end, "SELECT_CARS")
        end)
        return
    end

    if is_up_input(key, action) then
        App.prestart_cursor = ((App.prestart_cursor - 2) % PRESTART_ITEM_COUNT) + 1
        ml.play_2d_sound(SFX.NAV, 100)
        return
    end

    if is_down_input(key, action) then
        App.prestart_cursor = (App.prestart_cursor % PRESTART_ITEM_COUNT) + 1
        ml.play_2d_sound(SFX.NAV, 100)
        return
    end

    local dir = 0
    if is_left_input(key, action) then dir = -1
    elseif is_right_input(key, action) then dir = 1 end

    if dir ~= 0 then
        local c = App.prestart_cursor
        if c == 1 then
            local step = MenuFlow.is_fast_step_held() and 5 or 1
            local pcount = math.max(1, tonumber(App.player_count) or 1)
            local min_cpu = App.get_min_cpu_count()
            local max_cpu = math.max(min_cpu, MAX_TOTAL_CARS - pcount)
            App.opt_cpu_count = clamp(App.opt_cpu_count + dir * step, min_cpu, max_cpu)
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 2 then
            local step = MenuFlow.is_fast_step_held() and 5 or 1
            App.opt_laps_override = clamp(App.opt_laps_override + dir * step, 0, MAX_LAPS_OVERRIDE)
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 3 then
            local total = math.max(1, #App.point_schemes)
            App.opt_scheme_idx = ((App.opt_scheme_idx - 1 + dir) % total) + 1
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 4 then
            App.opt_pickups = not App.opt_pickups
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 5 then
            local avail = CustomCpuClasses.get_available_player_class_indices(cup)
            local pos = 1
            for i = 1, #avail do
                if avail[i] == App.opt_player_class_idx then
                    pos = i
                    break
                end
            end
            local next_pos = ((pos - 1 + dir) % #avail) + 1
            App.opt_player_class_idx = avail[next_pos]
            local _, _, force_pool = CustomCpuClasses.resolve_effective_cpu_class(App.opt_cpu_class_idx, App.opt_player_class_idx)
            if force_pool then
                App.opt_allow_custom = true
            end
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 6 then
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
            local _, _, force_pool = CustomCpuClasses.resolve_effective_cpu_class(App.opt_cpu_class_idx, App.opt_player_class_idx)
            if force_pool then
                App.opt_allow_custom = true
            end
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 7 then
            local _, _, force_pool = CustomCpuClasses.resolve_effective_cpu_class(App.opt_cpu_class_idx, App.opt_player_class_idx)
            if force_pool then
                App.opt_allow_custom = true
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
            else
                App.opt_allow_custom = not App.opt_allow_custom
                if App.opt_cpu_class_idx == 10 and not is_superpro_class_available() then
                    App.opt_cpu_class_idx = 9 -- Fall back Super Pro -> Pro when switching to Stock Only
                end
                ml.play_2d_sound(SFX.NAV, 100)
            end
        elseif c == 8 then
            App.opt_cpu_custom_skins = not App.opt_cpu_custom_skins
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == 9 then
            App.prestart_action_col = ((App.prestart_action_col - 1 + dir) % 3) + 1
            ml.play_2d_sound(SFX.NAV, 100)
        elseif c == PRESTART_ITEM_COUNT then
            -- When START CHAMPIONSHIP is selected and track list overflows, Left/Right scrolls the track list up/down
            local sw, sh = ml.get_screen_size()
            local lay = UI.get_prestart_layout(sw, sh)
            if lay.max_scroll > 0 then
                local prev = App.prestart_track_scroll or 0
                local next_scroll = clamp(prev + dir, 0, lay.max_scroll)
                if next_scroll ~= prev then
                    App.prestart_track_scroll = next_scroll
                    ml.play_2d_sound(SFX.NAV, 100)
                end
            end
        end
        return
    end

    if is_accept_input(key, action) then
        if App.prestart_cursor == 9 then
            local col = App.prestart_action_col or 1
            if col == 1 then
                -- Edit CUP Tracks -> transfer control to Left Panel
                App.prestart_mode = "LEFT_TRACKS"
                App.prestart_track_cursor = clamp(App.prestart_track_cursor or 1, 1, math.max(1, #stages + 1))
                UI.ensure_prestart_track_visible(App.prestart_track_cursor)
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            elseif col == 2 then
                -- Save the Cup -> validate or open Pre-Save window
                local reasons = UI.get_save_cup_block_reasons()
                if #reasons > 0 then
                    App.prestart_save_block_reasons = reasons
                    App.prestart_mode = "SAVE_BLOCKED"
                    ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                else
                    MenuFlow.open_save_cup_form()
                    ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
                end
            elseif col == 3 then
                -- Reset to Cup defaults -> Yes/No confirmation modal
                App.prestart_reset_choice = 2 -- Default to "No" for safety
                App.prestart_mode = "CONFIRM_RESET"
                ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            end
        elseif App.prestart_cursor == PRESTART_ITEM_COUNT then
            local start_reasons = UI.get_start_cup_block_reasons()
            if not cup or #start_reasons > 0 then
                App.prestart_save_block_reasons = (#start_reasons > 0) and start_reasons or { Locale.t("start_blocked_no_stages") }
                App.prestart_mode = "START_BLOCKED"
                ml.play_2d_sound(SFX.CANCEL, 100, 44100)
                return
            end
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            local scheme = App.point_schemes[App.opt_scheme_idx] or App.point_schemes[1]
            local effective_cup_name = select(1, UI.get_effective_cup_title())
            App.cup_name          = effective_cup_name
            App.cup_folder        = cup.folder
            App.stages            = CupParser.clone_stages(stages)
            App.stage_index       = 1
            App.stage_results     = {}
            App.active_points        = scheme and scheme.points or { 10, 6, 4, 3, 2, 1 }
            App.point_scheme_name    = scheme and scheme.name or ""
            App.prestart_initialized = false
            RosterManager.build()
            Persistence.save()
            UI.start_slide_out("PRE_START_SETTINGS", function()
                App.fade_timer  = 0
                App.fade_source = nil
                App.state       = "STAGE_TRANSITION_FADE"
                if ml.is_in_loading_screen and ml.is_in_loading_screen() then
                    log_info("Entered STAGE_TRANSITION_FADE from Pre-Start while ml.is_in_loading_screen()==true (bypassed safely).")
                end
            end)
        else
            -- Convenience: pressing Enter on a setting advances cursor toward Start
            App.prestart_cursor = math.min(PRESTART_ITEM_COUNT, App.prestart_cursor + 1)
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
        -- Returned to Frontend (or initial frontend boot)
        if not CustomCpuClasses.loaded then
            CustomCpuClasses.load_once()
        end
        MenuFlow.cancel_pending_transition()
        MenuFlow.cancel_prevmenu_repair()
        App.cup_cam_pulse_active             = false
        App.native_podium_quit_pending       = false
        App.native_podium_quit_gui21_patched = false
        SettingsBackup.restore_gui2_patch()
        SettingsBackup.restore_post_race_pause_buttons()
        SettingsBackup.set_finish_prompt_hidden(false)
        SettingsBackup.set_standings_pause(false)
        SettingsBackup.set_standings_override(false)
        SettingsBackup.set_gui20_override(false)
        SettingsBackup.set_gui2_override(false)
        SettingsBackup.set_cup_cam_override(false)
        SettingsBackup.set_nav_sfx_muted(false)
        SettingsBackup.restore_pause_patch()
        SettingsBackup.restore_temp_player_car_locks()
        SettingsBackup.set_track_sfx_muted(false)
        if ml.enable_hud then ml.enable_hud(true) end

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
    if App.state == "LOADING_RACE" or App.state == "RACING" or App.state == "WAITING_FOR_CONFIRM" then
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
        SettingsBackup.restore_post_race_pause_buttons()
        SettingsBackup.set_standings_pause(false)
        SettingsBackup.restore_pause_patch()
        SettingsBackup.set_standings_override(false)
        SettingsBackup.set_finish_prompt_hidden(true)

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
    if new_lap > App.get_live_race_laps() then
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
    update_last_input_mode(key)
    if ml.is_in_loading_screen() and not MenuFlow.is_frontend_setup_state() then return end

    -- -dev mock podium preview hotkey in frontend (completely inactive outside -dev mode)
    if not ml.is_in_race() and ml.is_dev_mode_enabled and ml.is_dev_mode_enabled() then
        if key == KEY.F8 and (App.state == "IDLE" or App.state == "PODIUM_CEREMONY") then
            Podium.start_mock_podium(ml.is_key_down(KEY.LSHIFT))
            return
        end
    end

    if App.state == "SELECT_CUP" then
        MenuFlow.handle_unified_cup_key(key, action)
        return
    end

    if App.state == "PRE_START_SETTINGS" then
        handle_prestart_key(key, action)
        return
    end

    if App.state == "WAITING_FOR_CONFIRM" then
        local cur_gui = ml.get_gui and ml.get_gui() or -1
        if cur_gui == 1 then
            if is_down_input(key, action) then
                App.post_race_gui1_last_dir = 1
            elseif is_up_input(key, action) then
                App.post_race_gui1_last_dir = -1
            end
            return
        end
        if cur_gui == -1 and ml.time_now() >= App.input_unlock_time and is_accept_input(key, action) then
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            compute_standings_rows_and_open_pre_tally(false)
        end
        return
    end

    if App.state == "POST_RACE_PRE_TALLY" or App.state == "POST_RACE_TALLYING" or App.state == "POST_RACE_FINAL" then
        if UI.is_anim_blocking("POST_RACE_STANDINGS") then return end
        local scroll_delta = 0
        if is_up_input(key, action) then scroll_delta = -1
        elseif is_down_input(key, action) then scroll_delta = 1
        elseif is_left_input(key, action) then scroll_delta = -6
        elseif is_right_input(key, action) then scroll_delta = 6 end

        if scroll_delta ~= 0 then
            if MenuFlow.is_native_podium_quit_armed() and ml.get_gui and ml.get_gui() == 1 and ml.set_current_gui_selected_response then
                local qidx = MenuFlow.find_current_gui1_quit_button()
                if qidx ~= nil then ml.set_current_gui_selected_response(qidx) end
            end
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
            if App.state == "POST_RACE_FINAL" and MenuFlow.is_native_podium_quit_armed() then
                -- Let RVGL's native GUI 1 Quit button handle Enter/A so custom frontends tear down & reload cleanly
                return
            end
            ml.play_2d_sound(SFX.CONFIRM, 100, 44100)
            if App.state == "POST_RACE_PRE_TALLY" then
                App.state = "POST_RACE_TALLYING"
                App.tally_timer = 0
                App.input_unlock_time = ml.time_now() + 0.30
            elseif App.state == "POST_RACE_TALLYING" then
                finalize_tally()
            else
                UI.start_slide_out("POST_RACE_STANDINGS", function()
                    App.fade_timer  = 0
                    App.fade_source = nil
                    App.state       = "STAGE_TRANSITION_FADE"
                end)
            end
        end
        return
    end

    if App.state == "PODIUM_CEREMONY" then
        if Podium.rt and Podium.rt.csv_modal then
            Podium.handle_csv_modal_key(key, action)
            return
        end

        if Podium.rt and (Podium.rt.phase == "FINAL_STANDINGS" or Podium.rt.phase == "FINAL_RACE_SUMMARY") then
            if key == KEY.S then
                Podium.open_csv_export()
                return
            end
        end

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
            local fast = (ml.is_key_down and KEY.LSHIFT) and ml.is_key_down(KEY.LSHIFT) or false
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
    if ml.is_in_loading_screen() and not MenuFlow.is_frontend_setup_state() then return end

    -- Frontend Menu Flow
    if not ml.is_in_race() then
        if not CustomCpuClasses.loaded and ml.get_game_mode() == 10 then
            CustomCpuClasses.load_once()
        end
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

        if App.state == "SELECT_CUP" then
            UI.draw_unified_cup_selector(dt)
        elseif App.state == "SELECT_CARS" then
            UI.draw_gui5_restriction_banner()
        elseif App.state == "PRE_START_SETTINGS" then
            UI.draw_prestart_settings(dt)
        end
        return
    end

    -- In-Race Flow
    if App.state == "RACING" then
        MenuFlow.update_pause_menu()
        poll_newly_finished_cars()

        -- Check if all human players have finished (using RVGL's live lap count in case external mods changed laps)
        local live_race_laps = App.get_live_race_laps()
        local all_humans_done = true
        for p = 0, App.player_count - 1 do
            local lap = ml.get_car_lap(p) or 0
            if lap <= live_race_laps and App.race_finish_times[p] == nil then
                all_humans_done = false
                break
            end
        end

        if all_humans_done then
            SettingsBackup.restore_pause_patch()
            SettingsBackup.set_finish_prompt_hidden(true)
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
        if are_all_roster_cars_finished() or (#App.roster <= MAX_NATIVE_CARS and ml.is_race_finished(true)) then
            App.all_cars_finished = true
        end
        -- Allow normal Esc pause & Up/Down spectating until Enter; grey out Restart Race / Next Track / View Replay if GUI 1 opens
        MenuFlow.update_post_race_pause_menu()
        if ml.get_gui() == -1 then
            UI.draw_waiting_for_confirm_prompt()
        end
        return
    end

    if App.state == "RETURNING_TO_PODIUM" then
        if App.native_podium_quit_pending then
            local standings_sliding = (UI.anim.active and UI.anim.screen == "POST_RACE_STANDINGS")
            local gui = ml.get_gui and ml.get_gui() or -1
            if gui == 21 and not App.native_podium_quit_gui21_patched then
                App.native_podium_quit_gui21_patched = true
                if ml.set_gui_yes_or_no_text then
                    ml.set_gui_yes_or_no_text(0, Locale.t("podium_quit_caption"))
                    ml.set_gui_yes_or_no_text(1, Locale.t("yes"))
                    ml.set_gui_yes_or_no_text(2, Locale.t("no"))
                end
                if ml.refresh_current_gui_size then
                    ml.refresh_current_gui_size()
                end
                if ml.set_current_gui_selected_response then
                    ml.set_current_gui_selected_response(0)
                end
            end

            if standings_sliding then
                UI.draw_post_race_standings(dt)
            end
        end
        return
    end

    if App.state == "STAGE_TRANSITION_FADE" then
        SettingsBackup.maintain_standings_pause()
        App.fade_timer = App.fade_timer + (dt or 0)
        UI.draw_stage_transition_fade(dt)
        if App.fade_timer >= FADE_SECONDS then
            SettingsBackup.set_standings_pause(false)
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
        local armed_quit = MenuFlow.is_native_podium_quit_armed()
        local quit_row   = armed_quit and MenuFlow.find_current_gui1_quit_button() or nil
        SettingsBackup.maintain_standings_pause(armed_quit, quit_row)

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
    MenuFlow.cancel_pending_transition()
    MenuFlow.cancel_prevmenu_repair()
    UI.reset_anim()
    SettingsBackup.restore_all()
    Podium.rt                  = nil
    App.state                    = "IDLE"
    App.cup_cam_pulse_active             = false
    App.native_podium_quit_pending       = false
    App.native_podium_quit_gui21_patched = false
    App.cup_cam_pulse_gui        = nil
    App.cup_cam_pulse_target_cid = nil
    App.cup_cam_pulse_started_at = 0
    App.cup_cam_pulse_hold       = 0
    App.cup_cam_saved_color      = nil
    App.cup_cam_saved_champ      = nil
    App.gui20_injected           = false
    App.gui20_response_id        = -1
    App.gui20_is_splitscreen     = false
    App.gui2_injected            = false
    App.is_single_player         = false
    MenuFlow.reset_setup_nav_state(true)
    App.idle_missing_gui_since   = nil
    App.stage_results          = {}
    App.fade_source            = nil
    App.pending_save           = nil
    App.active_yesno_mode      = nil
    App.gui20_remember         = false
    App.gui2_remember          = false
    App.cup_parse_error_modal       = nil
    App.cup_delete_modal            = nil
    App.cup_missing_cars_modal      = nil
    App.random_cars_setup_active    = false
    App.gui5_entered_at             = nil
    App.gui5_locks_applied          = false
    App.prestart_mode               = "RIGHT_MENU"
    App.prestart_editor             = nil
    App.prestart_save_form          = nil
    App.prestart_save_block_reasons = nil
    App.prestart_save_overwrite     = nil
    App.prestart_save_success       = nil
    App.opt_game_mode               = GameModes.DEFAULT
    App.opt_player_class_idx        = 1
    App.saved_player_class_label    = nil
    CustomCpuClasses.cup_embedded_class        = nil
    CustomCpuClasses.cup_embedded_player_class = nil
end

function on_quit()
    SettingsBackup.restore_all()
end

function shutdown()
    SettingsBackup.restore_all()
end
