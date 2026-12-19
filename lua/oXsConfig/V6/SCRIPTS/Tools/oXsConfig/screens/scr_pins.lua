-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_pins.lua
local ctx = ...
local scr = {}

local L = (ctx.lang and ctx.lang.pins) or {}

local DARK_GREEN = lcd.RGB(0, 115, 45)
local SEL_BLUE   = lcd.RGB(0, 95, 175)

local selectedGpio = 0      -- 0 .. 29
local focusArea    = 1      -- 1 = GPIO-Raster links, 2 = Funktions-Auswahl rechts, 3 = Zuweisen-Button
local showHelp     = false
local scanQueue    = {}
local scanIdx      = 0
local lastReqTime  = 0

local pinParams    = {}     -- Liste aller Pin-Parameter aus ctx.params
local gpioMap      = {}     -- gpioMap[0..29] = { param1, param2, ... }
local funcOptions  = {}     -- Gefilterte Auswahl-Liste fuer den gewaehlten GPIO
local selFunc      = nil

-- UMSCHALTER: true = 1-Paket-Schnellscan (0x0A), false = bewaehrter Einzelscan (0x05)
local FAST_PIN_SCAN = true
local gotHalf1, gotHalf2 = false, false

local function readInt32(buf, pos)
  local p1, p2, p3, p4 = pos, pos + 1, pos + 2, pos + 3
  local b1, b2, p3v, b4 = buf[p1], buf[p2], buf[p3], buf[p4]
  local val = ((b1 * 256 + b2) * 256 + p3v) * 256 + b4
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

local function isPinParamId(id)
  if (id >= 2 and id <= 31) or (id >= 99 and id <= 102) or (id >= 112 and id <= 114) then
    return true
  end
  return (id == 54 or id == 56 or id == 116)
end

local function isFuncAllowedOnGpio(paramId, gpio)
  if paramId >= 24 and paramId <= 27 then
    return (gpio >= 26 and gpio <= 29)
  end
  if paramId == 28 then
    return (gpio == 0 or gpio == 2 or gpio == 4 or gpio == 6 or gpio == 8 or gpio == 10 or
            gpio == 12 or gpio == 14 or gpio == 16 or gpio == 18 or gpio == 20 or gpio == 26)
  end
  if paramId == 29 then
    return (gpio == 1 or gpio == 3 or gpio == 5 or gpio == 7 or gpio == 9 or gpio == 11 or
            gpio == 13 or gpio == 15 or gpio == 17 or gpio == 19 or gpio == 21 or gpio == 27)
  end
  return (gpio >= 0 and gpio <= 29)
end

local function rebuildGpioMap()
  for g = 0, 29 do
    gpioMap[g] = {}
  end
  for i = 1, #pinParams do
    local p = pinParams[i]
    if p.loaded and p.gpio >= 0 and p.gpio <= 29 then
      local list = gpioMap[p.gpio]
      list[#list + 1] = p
    end
  end
end

local function rebuildFilteredFuncOptions()
  funcOptions = { { id = 0, label = L.opt_free or "Frei (deaktivieren)" } }
  for i = 1, #pinParams do
    local p = pinParams[i]
    if isFuncAllowedOnGpio(p.id, selectedGpio) then
      local shortName = string.gsub(p.name, "^Pin ", "")
      funcOptions[#funcOptions + 1] = {
        id    = p.id,
        label = string.format("#%d %s", p.id, shortName)
      }
    end
  end
  if selFunc then
    selFunc:setItems(funcOptions, 1)
  end
end

local function syncFuncWidgetToSelectedGpio()
  rebuildFilteredFuncOptions()
  if not selFunc or #funcOptions == 0 then return end
  local assigned = gpioMap[selectedGpio]
  local idx1 = 1
  local first = assigned and assigned[idx1] or nil
  if first then
    local targetId = first.id
    for i = 1, #funcOptions do
      if funcOptions[i].id == targetId then
        selFunc.index = i
        return
      end
    end
  end
  selFunc.index = 1
end

local function startFullPinScan()
  scanQueue = {}
  gotHalf1, gotHalf2 = false, false

  if FAST_PIN_SCAN then
    scanIdx = 1
    for i = 1, #pinParams do
      pinParams[i].loaded = false
      pinParams[i].gpio   = 255
    end
    rebuildGpioMap()
    lastReqTime = getTime()
    local sentOk = ctx.sendSubCmd(0x0A, { 0 })
    if not sentOk then
      ctx.addLog(L.log_scan_err or "ERR: Schnellscan fehlgeschlagen")
    end
    return
  end

  -- Fallback: klassischer Einzelscan (0x05)
  for i = 1, #pinParams do
    pinParams[i].loaded = false
    scanQueue[#scanQueue + 1] = pinParams[i].id
  end
  scanIdx = 1
  if #scanQueue > 0 then
    local i1 = 1
    lastReqTime = getTime()
    ctx.sendSubCmd(0x05, { scanQueue[i1] })
  end
end

local function applyPinAssignment()
  if not selFunc or #funcOptions == 0 then return end
  local chosen = funcOptions[selFunc.index]
  if not chosen then return end

  if chosen.id == 0 then
    local assigned = gpioMap[selectedGpio] or {}
    if #assigned == 0 then
      ctx.addLog(string.format(L.log_already_free or "GPIO %d ist bereits frei", selectedGpio))
      return
    end
    local b1, b2, b3, b4 = writeInt32(255)
    for i = 1, #assigned do
      local p = assigned[i]
      p.gpio = 255
      ctx.sendSubCmd(0x07, { p.id, b1, b2, b3, b4 })
    end
    rebuildGpioMap()
    ctx.addLog(string.format(L.log_freed_fmt or "GPIO %d freigegeben (255)", selectedGpio))
  else
    local b1, b2, b3, b4 = writeInt32(selectedGpio)
    ctx.sendSubCmd(0x07, { chosen.id, b1, b2, b3, b4 })
    for i = 1, #pinParams do
      if pinParams[i].id == chosen.id then
        pinParams[i].gpio = selectedGpio
        pinParams[i].loaded = true
        break
      end
    end
    rebuildGpioMap()
    ctx.addLog(string.format(L.log_assigned_fmt or "#%d -> GPIO %d gesendet", chosen.id, selectedGpio))
  end
end

function scr.init()
  L            = (ctx.lang and ctx.lang.pins) or L
  selectedGpio = 0
  focusArea    = 1
  showHelp     = false
  pinParams    = {}
  funcOptions  = { { id = 0, label = L.opt_free or "Frei (deaktivieren)" } }

  if ctx and ctx.params then
    for i = 1, #ctx.params do
      local p = ctx.params[i]
      if isPinParamId(p.id) then
        pinParams[#pinParams + 1] = { id = p.id, name = p.name, gpio = 255, loaded = false }
      end
    end
  end

  selFunc = ctx.SelectWidget.new({
    items    = funcOptions,
    index    = 1,
    formatFn = function(opt) return opt.label end
  })

  rebuildGpioMap()
  syncFuncWidgetToSelectedGpio()
  startFullPinScan()
end

function scr.onMessage(subCmd, data)
  -- Modus A: 1-Paket-Schnellscan (0x0B mit 31 Bytes: 4 Header + 27 gepackte 7-Bit-GPIOs)
  if FAST_PIN_SCAN and subCmd == 0x0B and #data >= 31 then
    for i = 1, #pinParams do
      pinParams[i].loaded = true
      pinParams[i].gpio   = 255
    end

    local bitBuf = 0
    local bitCnt = 0
    local inIdx  = 5
    for g = 0, 29 do
      while bitCnt < 7 do
        bitBuf = bitBuf + ((data[inIdx] or 0) * (2 ^ bitCnt))
        bitCnt = bitCnt + 8
        inIdx  = inIdx + 1
      end
      local ownerId = bitBuf % 128
      bitBuf = math.floor(bitBuf / 128)
      bitCnt = bitCnt - 7

      if ownerId > 0 then
        for i = 1, #pinParams do
          if pinParams[i].id == ownerId then
            pinParams[i].gpio = g
            break
          end
        end
      end
    end

    scanIdx = 0
    rebuildGpioMap()
    syncFuncWidgetToSelectedGpio()
    ctx.addLog(L.log_scan_ok or "Schnellscan fertig (30 GPIOs)")
    return
  end

  -- Modus B: Klassischer Einzelscan (0x06)
  if (not FAST_PIN_SCAN) and subCmd == 0x06 and #data >= 20 then
    local i5 = 5
    local pId = data[i5]
    local val = readInt32(data, 7)

    for i = 1, #pinParams do
      if pinParams[i].id == pId then
        pinParams[i].gpio   = val
        pinParams[i].loaded = true
        break
      end
    end

    rebuildGpioMap()

    if scanIdx > 0 and scanIdx <= #scanQueue and scanQueue[scanIdx] == pId then
      scanIdx = scanIdx + 1
      if scanIdx <= #scanQueue then
        lastReqTime = getTime()
        ctx.sendSubCmd(0x05, { scanQueue[scanIdx] })
      else
        scanIdx = 0
        syncFuncWidgetToSelectedGpio()
        ctx.addLog(string.format(L.log_scan_cnt_fmt or "Pin-Belegung geladen (%d)", #pinParams))
      end
    end
  end
end

local function drawButton(x, y, w, h, label, bgColor, isFocused)
  lcd.drawFilledRectangle(x, y, w, h, bgColor)
  lcd.drawRectangle(x, y, w, h, isFocused and YELLOW or WHITE)
  lcd.drawText(x + 6, y + math.floor((h - 14) / 2), label, SMLSIZE + WHITE)
end

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

local function getGpioSpecialHint(g)
  if g == 0 or g == 1 then
    return L.hw_uart0 or "Hardware: UART0 TX/RX + I2C"
  elseif g == 4 or g == 5 then
    return L.hw_uart1 or "Hardware: UART1 TX/RX + I2C"
  elseif g >= 26 and g <= 29 then
    return L.hw_adc or "Hardware: ADC0..3 (Volt 1..4)"
  end
  return L.hw_dio or "Digital I/O / PWM / PIO"
end

local function drawHelpBox()
  lcd.drawText(246, 52,  L.help_title or "Anleitung Pin-Manager:",      SMLSIZE + YELLOW)
  lcd.drawText(246, 68,  L.help_1     or "1. Links GPIO 0..29 antippen.", SMLSIZE + WHITE)
  lcd.drawText(246, 84,  L.help_2     or "   Gruen=Frei, Blau=Belegt,",   SMLSIZE + WHITE)
  lcd.drawText(246, 100, L.help_3     or "   Rot=Doppelbelegung!",        SMLSIZE + WHITE)
  lcd.drawText(246, 116, L.help_4     or "2. Rechts Funktion waehlen &",  SMLSIZE + WHITE)
  lcd.drawText(246, 132, L.help_5     or "   'Zuweisen & Senden' tippen.", SMLSIZE + WHITE)
  lcd.drawText(246, 150, L.help_6     or "Danach Tab 'Befehle' -> Save!", SMLSIZE + DARK_GREEN)
end

function scr.draw()
  if scanIdx > 0 and (getTime() - lastReqTime) > 70 then
    lastReqTime = getTime()
    if FAST_PIN_SCAN then
      ctx.sendSubCmd(0x0A, { 0 })
    elseif scanIdx <= #scanQueue then
      ctx.sendSubCmd(0x05, { scanQueue[scanIdx] })
    end
  end

  local idx1, idx2 = 1, 2

  for g = 0, 29 do
    local colIdx = (g < 15) and 0 or 1
    local rowIdx = (g % 15)
    local bx = 4 + colIdx * 116
    local by = 29 + rowIdx * 16

    local assigned = gpioMap[g] or {}
    local bg = DARK_GREEN
    local txt = string.format(L.gpio_free_fmt or "%02d: frei", g)

    if #assigned > 1 then
      local first = assigned[idx1]
      local sName = string.gsub(first.name, "^Pin ", "")
      bg = RED
      txt = string.format("%02d: !%dx %s", g, #assigned, sName)
    elseif #assigned == 1 then
      local first = assigned[idx1]
      local sName = string.gsub(first.name, "^Pin ", "")
      bg = SEL_BLUE
      txt = string.format("%02d: %s", g, sName)
    end

    if #txt > 14 then txt = string.sub(txt, 1, 14) end

    lcd.drawFilledRectangle(bx, by, 114, 15, bg)
    if g == selectedGpio then
      lcd.drawRectangle(bx, by, 114, 15, YELLOW)
    end
    lcd.drawText(bx + 3, by - 1, txt, SMLSIZE + WHITE)
  end

  lcd.drawRectangle(242, 30, 236, 156, GREY)
  local scanTag = (scanIdx > 0) and string.format(L.scan_load_fmt or " (Lade %d/%d)", scanIdx, #scanQueue) or ""
  lcd.drawText(248, 34, string.format("GPIO %d%s:", selectedGpio, scanTag), SMLSIZE + YELLOW)

  lcd.drawFilledRectangle(448, 32, 26, 18, showHelp and SEL_BLUE or DARKGREY)
  lcd.drawRectangle(448, 32, 26, 18, WHITE)
  lcd.drawText(455, 32, showHelp and "X" or "?", SMLSIZE + WHITE)

  if showHelp then
    drawHelpBox()
  else
    local assigned = gpioMap[selectedGpio] or {}
    if #assigned > 1 then
      local p1, p2 = assigned[idx1], assigned[idx2]
      lcd.drawText(248, 52, L.conflict_title or "KONFLIKT! Mehrfach belegt:", SMLSIZE + RED)
      lcd.drawText(248, 68, string.format(L.conflict_fmt or "#%d & #%d auf diesem Pin!", p1.id, p2.id), SMLSIZE + WHITE)
    elseif #assigned == 1 then
      local p1 = assigned[idx1]
      lcd.drawText(248, 52, string.format(L.assigned_fmt or "Belegt: #%d %s", p1.id, p1.name), SMLSIZE + YELLOW)
      lcd.drawText(248, 68, getGpioSpecialHint(selectedGpio), SMLSIZE + LIGHTGREY)
    else
      lcd.drawText(248, 52, L.status_free or "Status: FREI verfuegbar", SMLSIZE + DARK_GREEN)
      lcd.drawText(248, 68, getGpioSpecialHint(selectedGpio), SMLSIZE + LIGHTGREY)
    end

    lcd.drawText(248, 88, L.allowed_funcs or "Erlaubte Funktionen:", SMLSIZE + WHITE)
    if selFunc then
      selFunc:draw(248, 104, 224, 24, focusArea == 2)
    end

    drawButton(248, 134, 144, 26, L.btn_assign or "Zuweisen & Senden", DARK_GREEN, focusArea == 3)
    drawButton(396, 134, 76,  26, L.btn_reread or "Neu lesen", SEL_BLUE, false)
    lcd.drawText(248, 165, L.save_hint or "Danach Tab 'Befehle' -> Save!", SMLSIZE + LIGHTGREY)
  end
end

function scr.handleInput(event, ts)
  if selFunc and not showHelp then
    local handled, gotFocus = selFunc:handleInput(248, 104, 224, 24, event, ts, focusArea == 2)
    if gotFocus then focusArea = 2 end
    if handled then return end
  end

  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 444, 30, 32, 24) then
      showHelp = not showHelp
      return
    elseif not showHelp and isTapped(ts, 248, 134, 144, 26) then
      focusArea = 3
      applyPinAssignment()
      return
    elseif not showHelp and isTapped(ts, 396, 134, 76, 26) then
      startFullPinScan()
      return
    end

    for g = 0, 29 do
      local colIdx = (g < 15) and 0 or 1
      local rowIdx = (g % 15)
      local bx = 4 + colIdx * 116
      local by = 29 + rowIdx * 16
      if isTapped(ts, bx, by, 114, 15) then
        selectedGpio = g
        focusArea = 1
        syncFuncWidgetToSelectedGpio()
        return
      end
    end
  end

  if event == EVT_ENTER_BREAK then
    if focusArea == 1 then
      focusArea = 2
    elseif focusArea == 2 then
      focusArea = 3
    else
      applyPinAssignment()
      focusArea = 1
    end
  elseif event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST then
    if focusArea == 1 then
      selectedGpio = (selectedGpio + 1) % 30
      syncFuncWidgetToSelectedGpio()
    end
  elseif event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST then
    if focusArea == 1 then
      selectedGpio = (selectedGpio - 1) % 30
      syncFuncWidgetToSelectedGpio()
    end
  end
end

return scr
