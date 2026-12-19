-- /SCRIPTS/TOOLS/oXsConfig/lang_en.lua
return {
  main = {
    cat_all         = "All",
    log_ready       = "oXsConfig ready.",
    log_list_fmt    = "List loaded (%d)",
    rp_feedback     = "RP2040 Feedback:",
    scr_missing     = "Screen file missing:",

    tabs = { "Pins", "Param", "Volt", "Gyro", "Stabi", "Mix", "Cmds" },

    cmd_cal_fmt     = "Calibration (0x%02X)",
    cmd_names       = {
      [0x10] = "Gyro Horizontal-Cal",
      [0x11] = "Gyro 6-Pose Measure",
      [0x12] = "Gyro 6-Pose Finish",
      [0x13] = "Gyro Vertical-Cal",
      [0x14] = "Gyro Zero Offset",
      [0x20] = "Volt/Curr Auto-Cal",
      [0x30] = "Stabi Mix Auto-Learn"
    }
  },

  pins = {
    opt_free          = "Free (disable)",
    gpio_free_fmt     = "%02d: free",
    scan_load_fmt     = " (Load %d/%d)",

    log_scan_err      = "ERR: Fast scan failed",
    log_scan_ok       = "Fast scan done (30 GPIOs)",
    log_scan_cnt_fmt  = "Pinout loaded (%d)",
    log_already_free  = "GPIO %d is already free",
    log_freed_fmt     = "GPIO %d released (255)",
    log_assigned_fmt  = "#%d -> GPIO %d sent",

    hw_uart0          = "Hardware: UART0 TX/RX + I2C",
    hw_uart1          = "Hardware: UART1 TX/RX + I2C",
    hw_adc            = "Hardware: ADC0..3 (Volt 1..4)",
    hw_dio            = "Digital I/O / PWM / PIO",

    conflict_title    = "CONFLICT! Multiple functions:",
    conflict_fmt      = "#%d & #%d on this pin!",
    assigned_fmt      = "Used: #%d %s",
    status_free       = "Status: FREE available",

    allowed_funcs     = "Allowed functions:",
    btn_assign        = "Assign & Send",
    btn_reread        = "Re-read",
    save_hint         = "Then Tab 'Cmds' -> Save!",

    help_title        = "Pin Manager Guide:",
    help_1            = "1. Tap GPIO 0..29 on the left.",
    help_2            = "   Green=Free, Blue=Assigned,",
    help_3            = "   Red=Pin conflict!",
    help_4            = "2. Select function on right &",
    help_5            = "   tap 'Assign & Send'.",
    help_6            = "Then Tab 'Cmds' -> Save!"
  },

  params = {
    cat_all         = "All",
    cat_label       = "Category:",
    param_fmt       = "Parameter (%d/%d):",
    editor_label    = "New Value",
    loading         = "Loading...",
    btn_fetch       = "Fetch",
    btn_send        = "Send",
    tip_1           = "Tip: Then go to Tab 'Cmds'",
    tip_2           = "and run 'Save Config'!",

    detail_title    = "Parameter Details:",
    cur_prefix      = "Current: ",
    mode_enum       = "Mode: Fixed Option List",
    range_pin       = "Range: GPIO 0..29 / 255",
    range_ch        = "Range: Channel 1..16 / 255",
    min_prefix      = "Min: ",
    max_prefix      = "Max: ",
    wait_rp2040     = "Waiting for RP2040 data...",

    hint_yes        = "'Y' = YES (Active)",
    hint_no         = "'N' = NO (Off)",
    hint_on         = "Status: ON (1)",
    hint_off        = "Status: OFF (0)",
    hint_pin_off    = "255 = Pin disabled",
    hint_pin_fmt    = "RP2040 GPIO %d",
    hint_ch_off     = "255 = No channel",
    hint_ch_fmt     = "RC Channel %d",
    hint_disabled   = "255 = Disabled",

    enum_28 = {
      [255] = "255 = Pin disabled",
      [2]   = "RP2040 GPIO 2 (SDA)",
      [6]   = "RP2040 GPIO 6 (SDA)",
      [10]  = "RP2040 GPIO 10 (SDA)",
      [14]  = "RP2040 GPIO 14 (SDA)",
      [18]  = "RP2040 GPIO 18 (SDA)",
      [22]  = "RP2040 GPIO 22 (SDA)",
      [26]  = "RP2040 GPIO 26 (SDA)"
    },
    enum_29 = {
      [255] = "255 = Pin disabled",
      [3]   = "RP2040 GPIO 3 (SCL)",
      [7]   = "RP2040 GPIO 7 (SCL)",
      [11]  = "RP2040 GPIO 11 (SCL)",
      [15]  = "RP2040 GPIO 15 (SCL)",
      [19]  = "RP2040 GPIO 19 (SCL)",
      [23]  = "RP2040 GPIO 23 (SCL)",
      [27]  = "RP2040 GPIO 27 (SCL)"
    },

enum_32 = {
      ["67"] = "'C' = CRSF / ELRS",
      ["83"] = "'S' = FrSky S.Port",
      ["70"] = "'F' = FrSky F.Port",
      ["74"] = "'J' = Jeti ExBus",
      ["72"] = "'H' = Graupner HoTT",
      ["77"] = "'M' = Multiplex MSB",
      ["73"] = "'I' = FlySky IBus",
      ["88"] = "'X' = Spektrum SRXL2"
    },
    enum_42 = {
      ["85"] = "'U' = UBLOX GPS",
      ["78"] = "'N' = NMEA GPS",
      ["67"] = "'C' = CADIS GPS"
    },
    enum_44 = {
      ["72"] = "'H' = Hold (Last pos)",
      ["67"] = "'C' = Custom (Fixed values)"
    },
    enum_53 = {
      ["0"] = "0 = Normal (OFF)",
      ["1"] = "1 = Inverted (ON)"
    },
    enum_57 = {
      ["255"] = "255 = No ESC",
      ["72"]  = "'H' = Hobbywing",
      ["75"]  = "'K' = Kontronik",
      ["74"]  = "'J' = Jeti",
      ["67"]  = "'C' = Castle",
      ["66"]  = "'B' = BLHeli / KISS"
    },
    enum_93 = {
      ["1"] = "1 = Normal",
      ["2"] = "2 = Medium",
      ["3"] = "3 = Strong"
    },
    enum_94 = {
      ["1"] = "1 = Factor x2",
      ["2"] = "2 = Factor x4",
      ["3"] = "3 = Factor x8",
      ["4"] = "4 = Factor x16"
    },
    enum_96 = {
      ["0"]  = "0 = OFF",
      ["1"]  = "1 = ON",
      ["78"] = "'N' = NO (OFF)",
      ["89"] = "'Y' = YES (ON)"
    },
    enum_115 = {
      ["0"] = "0 = Off",
      ["1"] = "1 = LTM",
      ["2"] = "2 = LTM SIM",
      ["3"] = "3 = FRSKY",
      ["4"] = "4 = FRSKY SIM"
    },
    enum_120 = {
      ["78"] = "'N' = NO (OFF)",
      ["89"] = "'Y' = YES (ON)",
      ["0"]  = "0 = OFF",
      ["1"]  = "1 = ON"
    },
    enum_148 = {
      [0] = "0 = Standard RP2040",
      [1] = "1 = Pimoroni Servo 2040"
  }
  },

  volt = {
    input_names      = { "Volt 1", "Volt 2", "Volt 3", "Volt 4" },
    input_fmt        = "%d/%d: %s (ID %d)",
    sensor_fmt       = "Sensor (%d/%d): %s",

    target_curr      = "1. Load Target",
    target_volt      = "1. Batt Target",
    scale_label      = "2. Divider Scale",
    loading          = "Loading...",

    log_not_loaded   = "ERR: Data not loaded yet!",
    log_scale_wait   = "ERR: Scale not loaded yet!",
    log_val_low      = "ERR: Value too low (<=0.05)",
    log_offset_fmt   = "Zero Offset=%dmV",

    btn_auto         = "Auto-Calibrate & Send",
    btn_zero_curr    = "Zero Current (0.00 A)",
    btn_send_scale   = "Send Divider Scale",

    box_title_fmt    = "Calibration (%s):",
    ist_fmt          = "Telemetry Act:  %.2f %s",
    soll_fmt         = "Meter Target:   %.2f %s",
    diff_fmt         = "Deviation:      %+.2f %s",
    curr_info_fmt    = "Offset: %d mV | Scale: %.3f",
    new_scale_fmt    = "New Divider Scale: %.3f",
    help_hint        = "Tap [?] for instructions",
    meas_point       = "Measure: Directly at battery",

    help_title_fmt   = "Guide (%s):",
    help_curr_1      = "1. Motor OFF (zero current).",
    help_curr_2      = "2. Press 'Zero Current'.",
    help_curr_3      = "3. Half throttle -> read meter.",
    help_curr_4      = "4. Set target & Auto-Calibrate.",
    help_volt_1      = "1. Measure battery directly",
    help_volt_2      = "   (BEFORE voltage divider).",
    help_volt_3      = "2. Enter reading as target.",
    help_volt_4      = "3. Press 'Auto-Calibrate'.",
    help_save        = "Then Tab 'Cmds' -> Save!"
  },

  gyro = {
    status_ready    = "Ready for calibration",
    status_reset    = "6-Pose discarded (Reset)",
    status_horiz    = "Sending Horizontal-Cal...",
    status_vert     = "Sending Vertical-Cal...",
    status_gyro0    = "Sending Gyro Zero...",
    status_meas_fmt = "Measuring pose %d/6...",
    status_calc     = "Computing 6-Pose...",

    pose1_name      = "1: Normal (Level)",
    pose1_short     = "1: Normal",
    pose1_hint      = "Model level on table.",

    pose2_name      = "2: Inverted (Upside down)",
    pose2_short     = "2: Inverted",
    pose2_hint      = "Model 180 deg upside down.",

    pose3_name      = "3: Left Wing Down",
    pose3_short     = "3: Left Wing",
    pose3_hint      = "Left wing vertical down.",

    pose4_name      = "4: Right Wing Down",
    pose4_short     = "4: Right Wing",
    pose4_hint      = "Right wing vertical down.",

    pose5_name      = "5: Nose Up",
    pose5_short     = "5: Nose Up",
    pose5_hint      = "Fuselage vertical, nose up.",

    pose6_name      = "6: Nose Down",
    pose6_short     = "6: Nose Down",
    pose6_hint      = "Fuselage vertical, nose down.",

    sec1_title      = "1. Mounting & Gyro Zero:",
    btn_horiz       = "Horiz",
    btn_vert        = "Vert",
    btn_gyro0       = "Gyro0",

    sec2_title      = "2. 6-Pose Calibration:",
    btn_measure     = "Measure current pose",
    btn_finish      = "Finish",
    btn_reset       = "Reset",
    progress_fmt    = "Progress (%d/6 - Tap=Select):",

    title_1a        = "1a: Horizontal (Level)",
    title_1b        = "1b: Vertical (Nose Up)",
    title_1c        = "1c: Gyro Zero Offset",
    live_deg        = "Live (deg)",

    hint_1a         = "Place model level on table.",
    hint_1b         = "Hold vertical, nose up!",
    hint_1c         = "Keep model still -> Gyro0",

    help_title      = "Gyro Calibration Guide:",
    help_1          = "1. Press Horiz, Vert & Gyro0.",
    help_2          = "2. Measure all 6 poses still.",
    help_3          = "3. Moved? Tap box 1-6 to",
    help_4          = "   repeat or press 'Reset'.",
    help_5          = "4. 'Finish' -> go to Tab Cmds",
    help_6          = "   and run 'Save Config'!"
  },

  stabi = {
    roll_name     = "1: Aileron (Roll)",
    roll_short    = "Ail (Roll)",
    roll_test1    = "Tilt model to the RIGHT:",
    roll_test2    = "Right aileron must go DOWN!",

    pitch_name    = "2: Elevator (Pitch)",
    pitch_short   = "Ele (Pitch)",
    pitch_test1   = "Tilt model nose DOWN:",
    pitch_test2   = "Elevator must go UP!",

    yaw_name      = "3: Rudder (Yaw)",
    yaw_short     = "Rud (Yaw)",
    yaw_test1     = "Turn model nose RIGHT:",
    yaw_test2     = "Rudder must go LEFT!",

    log_ch_set    = "Channels set: %d/%d/%d",
    log_no_mix    = "ERR: No mixers detected!",

    axis_fmt      = "Axis (%d/%d): %s",
    gain_label    = "Axis Gain (0..127)",
    btn_send_ch   = "Send Channels CH %d/%d/%d",
    btn_send_gain = "Send Axis Gain",
    loading       = "Loading...",

    mode_stab     = "Mode (Stabilize):",
    mode_hold     = "Mode (Hold):",
    mode_load     = "Mode (Loading...):",
    ctrl_ch       = "Control CH (#59):",

    gain_info     = "Axis Gain: %d (%d %%)",
    mix_info      = "EdgeTX Mix: A=%d E=%d R=%d",
    ground_test   = "Ground Check (Stabi ON):",
    help_hint     = "Tap [?] for instructions",

    help_title    = "Stabi Setup Guide:",
    help_1        = "1. Send A/E/R channels.",
    help_2        = "2. Set Axis Gain (0..127).",
    help_3        = "3. Check: Stabilize vs Hold.",
    help_4        = "4. Control CH (#59) via -/+.",
    help_5        = "Then Tab 'Cmds' -> Save!"
  },

  mix = {
    log_no_mix     = "ERR: No control mixers!",
    log_sent_fmt   = "Auto-Learn (%d CH) sent!",
    log_read_ok    = "EdgeTX mixers read",

    title_slots    = "Surface Mapping (%d CH):",
    btn_read       = "1. Read EdgeTX Mixers",
    btn_send       = "2. Send & Save to Flash",
    note_1         = "Includes Input, Mixer, Diff",
    note_2         = "and Servo Min/Max/Reverse!",

    detail_title   = "Channel Details (us):",
    detail_ch_fmt  = "CH%d: Mid %d (%d..%d)",
    detail_hint1   = "Tap Q/H/S slot for details",
    detail_hint2   = "Tap [?] for instructions",
    no_channels    = "No control surfaces found.",

    help_title     = "Stickless Auto-Learn:",
    help_1         = "Reads Input weights, Mixers",
    help_2         = "(Diff/V-Tail/Delta) and",
    help_3         = "Output Min/Max from EdgeTX",
    help_4         = "to compute exact us throws",
    help_5         = "without moving sticks!"
  },

  commands = {
    title_sec       = "System Commands:",
    btn_exec        = "Execute Command",
    btn_confirm_del = "REALLY ERASE FLASH?",
    log_warn        = "WARNING: Press again!",
    log_send_prefix = "Sending: ",

    unsaved_fmt     = "Unsaved (%d):",
    all_saved       = "All saved in Flash.",
    more_fmt        = "... +%d more changes",

    save_title      = "Save Config (Flash)",
    save_desc       = {
      "Saves all modified",
      "parameters permanently to",
      "RP2040 Flash memory.",
      "No reboot required."
    },

    reboot_title    = "Save & Reboot",
    reboot_desc     = {
      "Saves configuration to",
      "Flash and immediately",
      "reboots the RP2040.",
      "Required for Pin/PID changes!"
    },

    drop_title      = "Drop & Reboot",
    drop_desc       = {
      "Immediately reboots the",
      "RP2040 WITHOUT saving.",
      "Discards all unsaved test",
      "changes in RAM."
    },

    reset_title     = "Erase Flash (Reset)",
    reset_desc      = {
      "WARNING: Resets ALL values",
      "back to factory defaults",
      "and reboots the",
      "RP2040 immediately!"
    },

    exit_title      = "Exit Script",
    exit_desc       = {
      "Closes oXsConfig and",
      "returns to EdgeTX menu.",
      "Do not forget Save Config",
      "before exiting!"
    }
  }
}
