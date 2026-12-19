-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_cal_stabi.lua
local ctx = ...
local scr = {}

local L = (ctx.lang and ctx.lang.stabi) or {}

local DARK_GREEN = lcd.RGB(0, 115, 45)
local SEL_BLUE   = lcd.RGB(0, 95, 175)

local axisIdx     = 1 -- 1 = Roll (ID 90), 2 = Pitch (ID 91), 3 = Yaw (ID 92)
local focusRow    = 3 -- 1=Kanaele Q/H/S, 2=Achse, 3=Gain, 4=Gain senden, 5=Modus-Haken, 6=Steuer-CH
local showHelp    = false
local lastReqTime = 0
local detectedCh  = { ail = 0, ele = 0, rud = 0 }

local axes = {
  {
    id = 90, chanId = 60,
    name  = L.roll_name  or "1: Querruder (Roll)",
    short = L.roll_short or "Quer (Roll)",
    val = 127, loaded = false,
    test1 = L.roll_test1 or "Modell nach RECHTS kippen:",
    test2 = L.roll_test2 or "Rechtes Querruder muss RUNTER!"
  },
  {
    id = 91, chanId = 61,
    name  = L.pitch_name  or "2: Hoehenruder (Pitch)",
    short = L.pitch_short or "Hoehe (Pitch)",
    val = 127, loaded = false,
    test1 = L.pitch_test1 or "Modell-Nase nach UNTEN:",
    test2 = L.pitch_test2 or "Hoehenruder muss nach OBEN!"
  },
  {
    id = 92, chanId = 62,
    name  = L.yaw_name  or "3: Seitenruder (Yaw)",
    short = L.yaw_short or "Seite (Yaw)",
    val = 127, loaded = false,
    test1 = L.yaw_test1 or "Modell-Nase nach RECHTS:",
    test2 = L.yaw_test2 or "Seitenruder muss nach LINKS!"
  }
}

local autolevel = { id = 96, val = 0, loaded = false }
local ctrlChan  = { id = 59, val = 5, loaded = false }
local selAxis   = nil
local edGain    = nil

local function readInt32(buf, pos)
  local p1, p2, p3, p4 = pos, pos + 1, pos + 2, pos + 3
  local b1, b2, b3, b4 = buf[p1], buf[p2], buf[p3], buf[p4]
  local val = ((b1 * 256 + b2) * 256 + b3) * 256 + b4
  if val >= 2147483648 then val = val - 4294967296 end
  return val
end

local function writeInt32(val)
  if val < 0 then val = val + 4294967296 end
  local b4 = val % 256; val = math.floor(val / 256)
  local b3 = val % 256; val = math.floor(val / 256)
  local b2 = val % 256; val = math.floor(val / 256)
  local b1 = val % 256
  return b1, b2, b3, b4
end

local function detectEdgeTxChannels()
  detectedCh = { ail = 0, ele = 0, rud = 0 }

  local ailInfo = getFieldInfo("ail")
  local eleInfo = getFieldInfo("ele")
  local rudInfo = getFieldInfo("rud")

  local stickIds = {
    ail = ailInfo and ailInfo.id or nil,
    ele = eleInfo and eleInfo.id or nil,
    rud = rudInfo and rudInfo.id or nil
  }

  local inputIds = { ail = nil, ele = nil, rud = nil }
  if model and model.getInput then
    for idx = 0, 31 do
      local inp = model.getInput(idx, 0)
      if inp and inp.source then
        local inField = getFieldInfo("input" .. tostring(idx + 1))
        if inField then
          if not inputIds.ail and stickIds.ail and inp.source == stickIds.ail then
            inputIds.ail = inField.id
          elseif not inputIds.ele and stickIds.ele and inp.source == stickIds.ele then
            inputIds.ele = inField.id
          elseif not inputIds.rud and stickIds.rud and inp.source == stickIds.rud then
            inputIds.rud = inField.id
          end
        end
      end
    end
  end

  if not model or not model.getMixesCount or not model.getMix then return end

  for ch = 0, 15 do
    if model.getMixesCount(ch) > 0 then
      local mix = model.getMix(ch, 0)
      if mix and mix.source then
        local s = mix.source
        if detectedCh.ail == 0 and (s == inputIds.ail or s == stickIds.ail) then
          detectedCh.ail = ch + 1
        end
        if detectedCh.ele == 0 and (s == inputIds.ele or s == stickIds.ele) then
          detectedCh.ele = ch + 1
        end
        if detectedCh.rud == 0 and (s == inputIds.rud or s == stickIds.rud) then
          detectedCh.rud = ch + 1
        end
      end
    end
  end
end

local function applyDetectedChannelsToOxs()
  local list = {
    { ch = detectedCh.ail, id = 60 },
    { ch = detectedCh.ele, id = 61 },
    { ch = detectedCh.rud, id = 62 }
  }
  local count = 0
  for i = 1, 3 do
    local entry = list[i]
    if entry.ch >= 1 and entry.ch <= 16 then
      local b1, b2, b3, b4 = writeInt32(entry.ch)
      ctx.sendSubCmd(0x07, { entry.id, b1, b2, b3, b4 })
      count = count + 1
    end
  end
  if count > 0 then
    ctx.addLog(string.format(L.log_ch_set or "Kanaele gesetzt: %d/%d/%d", detectedCh.ail, detectedCh.ele, detectedCh.rud))
  else
    ctx.addLog(L.log_no_mix or "ERR: Keine Mischer erkannt!")
  end
end

local function requestNextMissingParam()
  lastReqTime = getTime()
  local ax = axes[axisIdx]
  if not ax.loaded then
    ctx.sendSubCmd(0x05, { ax.id })
  elseif not autolevel.loaded then
    ctx.sendSubCmd(0x05, { autolevel.id })
  elseif not ctrlChan.loaded then
    ctx.sendSubCmd(0x05, { ctrlChan.id })
  end
end

local function requestStabiParams()
  axes[axisIdx].loaded = false
  requestNextMissingParam()
end

local function sendAxisGain(newVal)
  local ax = axes[axisIdx]
  if not ax.loaded then return end
  if newVal < 0 then newVal = 0 end
  if newVal > 127 then newVal = 127 end
  ax.val = newVal
  if edGain then edGain.value = newVal end
  local b1, b2, b3, b4 = writeInt32(newVal)
  ctx.sendSubCmd(0x07, { ax.id, b1, b2, b3, b4 })
end

local function toggleAutolevel()
  if not autolevel.loaded then
    ctx.sendSubCmd(0x05, { autolevel.id })
    return
  end
  local nextVal
  if autolevel.val == 78 or autolevel.val == 89 then
    nextVal = (autolevel.val == 89) and 78 or 89
  else
    nextVal = (autolevel.val == 0) and 1 or 0
  end
  autolevel.val = nextVal
  local b1, b2, b3, b4 = writeInt32(nextVal)
  ctx.sendSubCmd(0x07, { autolevel.id, b1, b2, b3, b4 })
end

local function sendControlChannel(newCh)
  if newCh < 1 then newCh = 16 end
  if newCh > 16 then newCh = 1 end
  ctrlChan.val = newCh
  local b1, b2, b3, b4 = writeInt32(newCh)
  ctx.sendSubCmd(0x07, { ctrlChan.id, b1, b2, b3, b4 })
end

function scr.init()
  L        = (ctx.lang and ctx.lang.stabi) or L
  axisIdx  = 1
  focusRow = 3
  showHelp = false

  selAxis = ctx.SelectWidget.new({
    items    = axes,
    index    = axisIdx,
    formatFn = function(ax, idx, cnt)
      return string.format(L.axis_fmt or "Achse (%d/%d): %s", idx, cnt, ax.short)
    end,
    onChange = function(idx)
      axisIdx = idx
      local ax = axes[axisIdx]
      if edGain then edGain.value = ax.val end
      requestStabiParams()
    end
  })

  edGain = ctx.NumEditor.new({
    label    = L.gain_label or "Achsen-Gain (0..127)",
    value    = 127,
    min      = 0,
    max      = 127,
    scale    = 1,
    unit     = "",
    onChange = function(v)
      axes[axisIdx].val = v
    end
  })

  detectEdgeTxChannels()
  requestStabiParams()
end

function scr.onMessage(subCmd, data)
  if subCmd == 0x06 and #data >= 20 then
    local idxId = 5
    local pId = data[idxId]
    local val = readInt32(data, 7)

    for i = 1, 3 do
      if axes[i].id == pId then
        if val < 0 then val = 0 end
        if val > 127 then val = 127 end
        axes[i].val = val
        axes[i].loaded = true
        if i == axisIdx and edGain then
          edGain.value = val
        end
      end
    end

    if pId == autolevel.id then
      autolevel.val = val
      autolevel.loaded = true
    elseif pId == ctrlChan.id then
      if val >= 1 and val <= 16 then
        ctrlChan.val = val
      end
      ctrlChan.loaded = true
    end

    requestNextMissingParam()
  end
end

local function drawButton(x, y, w, h, label, bgColor, isFocused)
  lcd.drawFilledRectangle(x, y, w, h, bgColor)
  lcd.drawRectangle(x, y, w, h, isFocused and (COLOR_THEME_WARNING or YELLOW) or WHITE)
  lcd.drawText(x + 8, y + math.floor((h - 14) / 2), label, SMLSIZE + WHITE)
end

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

local function drawHelpBox()
  lcd.drawText(246, 52,  L.help_title or "Anleitung Stabi-Setup:",        SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
  lcd.drawText(246, 68,  L.help_1     or "1. Kanaele Q/H/S senden.",      SMLSIZE + WHITE)
  lcd.drawText(246, 84,  L.help_2     or "2. Achsen-Gain (0..127) setzen.", SMLSIZE + WHITE)
  lcd.drawText(246, 100, L.help_3     or "3. Haken: Stabilize vs. Hold.", SMLSIZE + WHITE)
  lcd.drawText(246, 116, L.help_4     or "4. Steuer-CH (#59) mit -/+.",   SMLSIZE + WHITE)
  lcd.drawText(246, 136, L.help_5     or "Danach Tab 'Befehle' -> Save!", SMLSIZE + DARK_GREEN)
end

function scr.draw()
  local ax = axes[axisIdx]
  if (not ax.loaded or not autolevel.loaded or not ctrlChan.loaded) and (getTime() - lastReqTime) > 80 then
    requestNextMissingParam()
  end

  local c1 = detectedCh.ail or 0
  local c2 = detectedCh.ele or 0
  local c3 = detectedCh.rud or 0

  -- 1. Kanaele Q/H/S senden (y=32, h=26)
  local chLabel = string.format(L.btn_send_ch or "Kanaele CH %d/%d/%d senden", c1, c2, c3)
  drawButton(6, 32, 226, 26, chLabel, SEL_BLUE, focusRow == 1)

  -- 2. Achsenwahl als SelectWidget (y=64, h=26)
  if selAxis then selAxis:draw(6, 64, 226, 26, focusRow == 2) end

  -- 3. NumEditor fuer Gain 0..127 (y=96..138)
  local loadTxt = nil
  if not ax.loaded then loadTxt = L.loading or "Lade..." end
  if edGain then edGain:draw(6, 96, focusRow == 3, loadTxt) end

  -- 4. Gain senden (y=144, h=26)
  drawButton(6, 144, 226, 26, L.btn_send_gain or "Achsen-Gain senden", DARK_GREEN, focusRow == 4)

  -- 5. Kompakte Checkbox (Haken) fuer Modus Stabilize/Hold
  local alActive = (autolevel.val == 1 or autolevel.val == 89)
  local chkY = 178
  if focusRow == 5 then
    lcd.drawRectangle(4, chkY - 2, 230, 24, YELLOW)
  end
  local modeInfo = autolevel.loaded
    and (alActive and (L.mode_stab or "Modus (Stabilize):") or (L.mode_hold or "Modus (Hold):"))
    or  (L.mode_load or "Modus (Lade...):")
  lcd.drawText(6, chkY + 2, modeInfo, SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))

  lcd.drawFilledRectangle(212, chkY, 20, 20, alActive and DARK_GREEN or (COLOR_THEME_SECONDARY1 or DARKGREY))
  lcd.drawRectangle(212, chkY, 20, 20, WHITE)
  if alActive then
    lcd.drawText(217, chkY + 1, "x", SMLSIZE + WHITE)
  end

  -- 6. Steuer-Servokanal (#59) mit separaten [-] und [+] Tasten (y=208, h=28)
  local stY = 208
  if focusRow == 6 then
    lcd.drawRectangle(4, stY - 2, 230, 32, YELLOW)
  end
  lcd.drawText(6, stY + 6, L.ctrl_ch or "Steuer-CH (#59):", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))

  lcd.drawFilledRectangle(120, stY, 30, 28, SEL_BLUE)
  lcd.drawRectangle(120, stY, 30, 28, WHITE)
  lcd.drawText(131, stY + 5, "-", SMLSIZE + WHITE)

  lcd.drawFilledRectangle(152, stY, 48, 28, COLOR_THEME_SECONDARY1 or DARKGREY)
  lcd.drawRectangle(152, stY, 48, 28, WHITE)
  local chStr = ctrlChan.loaded and ("CH " .. tostring(ctrlChan.val)) or "..."
  lcd.drawText(160, stY + 5, chStr, SMLSIZE + WHITE)

  lcd.drawFilledRectangle(202, stY, 30, 28, SEL_BLUE)
  lcd.drawRectangle(202, stY, 30, 28, WHITE)
  lcd.drawText(213, stY + 5, "+", SMLSIZE + WHITE)

  -- Rechte Seite oben: Wirkrichtungs-Pruefbox + [?] Hilfe
  lcd.drawRectangle(242, 30, 236, 156, GREY)
  lcd.drawText(248, 34, ax.name, SMLSIZE + (COLOR_THEME_WARNING or YELLOW))

  lcd.drawFilledRectangle(448, 32, 26, 18, showHelp and SEL_BLUE or (COLOR_THEME_SECONDARY1 or DARKGREY))
  lcd.drawRectangle(448, 32, 26, 18, WHITE)
  lcd.drawText(455, 32, showHelp and "X" or "?", SMLSIZE + WHITE)

  if showHelp then
    drawHelpBox()
  else
    local pct = math.floor((ax.val * 100 / 127) + 0.5)
    lcd.drawText(248, 56, string.format(L.gain_info or "Achsen-Gain: %d (%d %%)", ax.val, pct), SMLSIZE + YELLOW)
    lcd.drawText(248, 74, string.format(L.mix_info or "EdgeTX Mischer: Q=%d H=%d S=%d", c1, c2, c3), SMLSIZE + DARK_GREEN)

    lcd.drawText(248, 102, L.ground_test or "Boden-Test (Stabi EIN):", SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
    lcd.drawText(248, 120, ax.test1, SMLSIZE + WHITE)
    lcd.drawText(248, 138, ax.test2, SMLSIZE + WHITE)
    lcd.drawText(248, 158, L.help_hint or "Tippe auf [?] fuer Anleitung", SMLSIZE + LIGHTGREY)
  end
end

function scr.handleInput(event, ts)
  if selAxis then
    local handled, gotFocus = selAxis:handleInput(6, 64, 226, 26, event, ts, focusRow == 2)
    if gotFocus then focusRow = 2 end
    if handled then return end
  end

  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 444, 30, 32, 24) then
      showHelp = not showHelp
    elseif isTapped(ts, 6, 32, 226, 26) then
      focusRow = 1
      applyDetectedChannelsToOxs()
    elseif isTapped(ts, 6, 110, 226, 28) then
      focusRow = 3
    elseif isTapped(ts, 6, 144, 226, 26) and edGain then
      focusRow = 4
      sendAxisGain(edGain.value)
    elseif isTapped(ts, 4, 176, 230, 24) then
      focusRow = 5
      toggleAutolevel()
    elseif isTapped(ts, 120, 208, 30, 28) then
      focusRow = 6
      sendControlChannel(ctrlChan.val - 1)
    elseif isTapped(ts, 202, 208, 30, 28) then
      focusRow = 6
      sendControlChannel(ctrlChan.val + 1)
    end
  end

  if edGain and axes[axisIdx].loaded and edGain:handleInput(6, 96, event, ts, focusRow == 3) then
    return
  end

  if event == EVT_ENTER_BREAK then
    if focusRow == 1 then
      applyDetectedChannelsToOxs()
    elseif focusRow == 4 and edGain then
      sendAxisGain(edGain.value)
    elseif focusRow == 5 then
      toggleAutolevel()
    elseif focusRow == 6 then
      sendControlChannel(ctrlChan.val + 1)
    else
      focusRow = (focusRow % 6) + 1
    end
  elseif event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST then
    if focusRow == 6 then
      sendControlChannel(ctrlChan.val + 1)
    else
      focusRow = (focusRow % 6) + 1
    end
  elseif event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST then
    if focusRow == 6 then
      sendControlChannel(ctrlChan.val - 1)
    else
      focusRow = (focusRow - 2) % 6 + 1
    end
  end
end

return scr
