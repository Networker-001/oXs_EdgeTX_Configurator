-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_cal_volt.lua
local ctx = ...
local scr = {}

local L = (ctx.lang and ctx.lang.volt) or {}

local DARK_GREEN = lcd.RGB(0, 115, 45)
local SEL_BLUE   = lcd.RGB(0, 95, 175)

local voltIdx    = 1
local focusRow   = 3 -- 1=Eingang, 2=Sensor, 3=Soll, 4=Scale, 5=Offset
local loadedSc   = false
local loadedOff  = false
local showHelp   = false
local cellCount  = 6 -- Standard 6S fuer Zellen-Vorschau (1..8S umschaltbar)

local selInput   = nil
local selSensor  = nil
local edTarget   = nil
local edScale    = nil
local edOffset   = nil

-- Standard-IDs (werden in init() automatisch um Volt 5..8 erweitert, falls in ctx.params vorhanden)
local voltScaleIds  = { 34, 35, 36, 37 }
local voltOffsetIds = { 38, 39, 40, 41 }
local inputNames    = { "Volt 1", "Volt 2", "Volt 3", "Volt 4" }
local sensorList    = { "RxBt", "Vfas", "A3", "A4", "Curr", "Bat%", "Cels", "Alt" }

-- Pro Kanal eigener Zustand inkl. gespeichertem Punkt 1 (p1RawMv, p1Soll) fuer 2-Punkt-Kalibrierung
local slotState = {}

local function ensureSlotState(idx)
  if not slotState[idx] then
    slotState[idx] = {
      sensorIdx   = (idx == 2 or idx == 12) and 5 or 1,
      targetCenti = (idx == 2 or idx == 12) and 0 or 2220,
      touched     = false,
      p1Set       = false,
      p1RawMv     = 0,
      p1Soll      = 0
    }
  end
  return slotState[idx]
end

local function detectVoltChannels()
  -- Standard 1..4 immer aktiv
  voltScaleIds  = { 34, 35, 36, 37 }
  voltOffsetIds = { 38, 39, 40, 41 }
  inputNames    = { "Volt 1", "Volt 2", "Volt 3", "Volt 4" }

  -- Falls oXs Volt 5..12 meldet, automatisch anhaengen
  if ctx and ctx.params then
    for i = 1, #ctx.params do
      local p = ctx.params[i]
      local num = string.match(p.name or "", "^Scale Volt (%d+)$")
      local n = tonumber(num)
      if n and n >= 5 and n <= 12 then
        voltScaleIds[n]  = p.id
        inputNames[n]    = "Volt " .. n
        -- Passende Offset-ID dazu suchen
        for j = 1, #ctx.params do
          if ctx.params[j].name == ("Offset Volt " .. n) then
            voltOffsetIds[n] = ctx.params[j].id
            break
          end
        end
      end
    end
  end

  for i = 1, #inputNames do
    ensureSlotState(i)
  end
end

local function readInt32(buf, pos)
  local b1, b2, b3, b4 = buf[pos], buf[pos + 1], buf[pos + 2], buf[pos + 3]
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

local function getLiveSensorValue(sIdx)
  local sName = sensorList[sIdx] or "RxBt"
  local val = getValue(sName)
  if type(val) == "table" then
    local sum = 0
    for i = 1, #val do sum = sum + (val[i] or 0) end
    return sum
  end
  return tonumber(val) or 0
end

-- Rechnet aktuellen ADC-Rohwert in mV aus Live-Wert, Scale und Offset zurueck
-- oXs Formel in voltage.cpp: Ist_mV = (ADC_mV * Scale) - Offset_mV
local function calcCurrentAdcMv(istVal)
  local scaleF = (edScale and edScale.value ~= 0) and (edScale.value / 1000.0) or 1.0
  local offMv  = edOffset and edOffset.value or 0
  return ((istVal * 1000.0) + offMv) / scaleF
end

local function syncTargetWithSensor(forceSync)
  local st = ensureSlotState(voltIdx)
  local sName = sensorList[st.sensorIdx] or "RxBt"
  local liveVal = getLiveSensorValue(st.sensorIdx)

  if sName == "Curr" then
    if liveVal > 0.5 and (forceSync or not st.touched) then
      st.targetCenti = math.floor((liveVal * 100.0) + 0.5)
    elseif forceSync or not st.touched then
      st.targetCenti = 0 -- Bei Strom sinnvoll mit 0.00 A (Punkt 1) starten
    end
  elseif liveVal > 0.1 and (forceSync or not st.touched) then
    local rounded = math.floor((liveVal * 100.0) + 0.5)
    if rounded >= 0 and rounded <= 6000 then
      st.targetCenti = rounded
    end
  end

  if selSensor then selSensor.index = st.sensorIdx end
  if edTarget then
    edTarget:configure({
      label = (sName == "Curr") and (L.target_curr or "Soll (A)") or (L.target_volt or "Soll (V)"),
      unit  = (sName == "Curr") and "A" or "V",
      min   = 0,
      max   = 6000,
      value = st.targetCenti
    })
  end
end

local lastVoltReq = 0

local function requestVoltParams()
  local sId = voltScaleIds[voltIdx] or 0
  local oId = voltOffsetIds[voltIdx] or 0
  loadedSc    = false
  loadedOff   = false
  lastVoltReq = getTime()
  if sId > 0 then ctx.sendSubCmd(0x05, { sId }) end
  if oId > 0 then ctx.sendSubCmd(0x05, { oId }) end
end

local function sendScaleAndOffset(newScale, newOffset)
  local sId = voltScaleIds[voltIdx] or 0
  local oId = voltOffsetIds[voltIdx] or 0
  if sId > 0 then
    local b1, b2, b3, b4 = writeInt32(newScale)
    ctx.sendSubCmd(0x07, { sId, b1, b2, b3, b4 })
  end
  if oId > 0 then
    local b1, b2, b3, b4 = writeInt32(newOffset)
    ctx.sendSubCmd(0x07, { oId, b1, b2, b3, b4 })
  end
end

-- Punkt 1 (Tief / Leer / Nullstrom) speichern
local function capturePoint1()
  if not loadedSc or not loadedOff or not edScale or not edOffset or not edTarget then
    ctx.addLog(L.log_not_loaded or "ERR: Werte noch nicht geladen!")
    return
  end
  local st = ensureSlotState(voltIdx)
  local istVal  = getLiveSensorValue(st.sensorIdx)
  local sollVal = edTarget.value / 100.0

  st.p1Set   = true
  st.p1RawMv = calcCurrentAdcMv(istVal)
  st.p1Soll  = sollVal

  -- Spezialfall: Wenn Soll == 0.00 (z.B. Nullstrom 0.00 A oder 0.00 V), Offset direkt anpassen!
  if math.abs(sollVal) < 0.005 then
    local scaleF = (edScale.value ~= 0) and (edScale.value / 1000.0) or 1.0
    local newOff = math.floor((st.p1RawMv * scaleF) + 0.5)
    edOffset.value = newOff
    sendScaleAndOffset(edScale.value, newOff)
    ctx.addLog(string.format("%s P1(0): Offset=%dmV", inputNames[voltIdx], newOff))
  else
    ctx.addLog(string.format("%s P1 gesetzt: %.2f", inputNames[voltIdx], sollVal))
  end
end

-- Punkt 2 (Hoch / Voll / Last) -> 2-Punkt- oder 1-Punkt-Abgleich ausfuehren
local function calibratePoint2AndSend()
  if not loadedSc or not loadedOff or not edScale or not edOffset or not edTarget then
    ctx.addLog(L.log_not_loaded or "ERR: Werte noch nicht geladen!")
    return
  end
  local st = ensureSlotState(voltIdx)
  local istVal  = getLiveSensorValue(st.sensorIdx)
  local sollVal = edTarget.value / 100.0

  if st.p1Set then
    -- 2-PUNKT-KALIBRIERUNG (aus P1 und P2 Scale UND Offset berechnen)
    local p2RawMv = calcCurrentAdcMv(istVal)
    local dAdc    = p2RawMv - st.p1RawMv
    local dSoll   = sollVal - st.p1Soll

    if math.abs(dAdc) < 5.0 then
      ctx.addLog("ERR: P1 und P2 zu dicht beieinander!")
      return
    end

    local newScaleF = (dSoll * 1000.0) / dAdc
    local newScale  = math.floor(newScaleF + 0.5)
    if newScale < 1 then newScale = 1 end

    local newOff = math.floor(((st.p1RawMv * (newScale / 1000.0)) - (st.p1Soll * 1000.0)) + 0.5)
    edScale.value  = newScale
    edOffset.value = newOff
    sendScaleAndOffset(newScale, newOff)
    ctx.addLog(string.format("%s 2-Pkt OK: S=%.3f O=%d", inputNames[voltIdx], newScale / 1000.0, newOff))
  else
    -- 1-PUNKT-KALIBRIERUNG (nur Scale anpassen, Offset bleibt)
    if istVal <= 0.05 then
      ctx.addLog("ERR: Ist-Wert zu klein (<=0.05)")
      return
    end
    local newScale = math.floor((edScale.value * (sollVal / istVal)) + 0.5)
    if newScale < 1 then newScale = 1 end
    edScale.value = newScale
    sendScaleAndOffset(newScale, edOffset.value)
    ctx.addLog(string.format("%s 1-Pkt OK: Scale=%.3f", inputNames[voltIdx], newScale / 1000.0))
  end
end


function scr.init()
  L = (ctx.lang and ctx.lang.volt) or L
  detectVoltChannels()
  voltIdx  = 1
  focusRow = 3
  showHelp = false

  selInput = ctx.SelectWidget.new({
    items    = inputNames,
    index    = voltIdx,
    formatFn = function(name, idx, cnt)
      local pId = voltScaleIds[idx] or 0
      return string.format("%d/%d: %s (ID %d)", idx, cnt, name, pId)
    end,
    onChange = function(idx)
      voltIdx = idx
      syncTargetWithSensor(false)
      requestVoltParams()
    end
  })

  selSensor = ctx.SelectWidget.new({
    items    = sensorList,
    index    = ensureSlotState(voltIdx).sensorIdx,
    formatFn = function(sName, idx, cnt)
      return string.format("Sensor (%d/%d): %s", idx, cnt, sName)
    end,
    onChange = function(idx)
      local st = ensureSlotState(voltIdx)
      st.sensorIdx = idx
      st.touched   = false
      syncTargetWithSensor(true)
    end
  })

  edTarget = ctx.NumEditor.new({
    label    = "Soll (V)",
    value    = 2220,
    min      = 0,
    max      = 6000,
    scale    = 100,
    unit     = "V",
    onChange = function(v)
      local st = ensureSlotState(voltIdx)
      st.targetCenti = v
      st.touched     = true
    end
  })

  edScale = ctx.NumEditor.new({
    label = "Scale",
    value = 1000,
    min   = 1,
    max   = 100000,
    scale = 1000,
    unit  = ""
  })

  edOffset = ctx.NumEditor.new({
    label = "Offset",
    value = 0,
    min   = -50000,
    max   = 50000,
    scale = 1,
    unit  = "mV"
  })

  syncTargetWithSensor(false)
  requestVoltParams()
end

function scr.onMessage(subCmd, data)
  if subCmd == 0x06 and #data >= 20 then
    local pId = data[5]
    local expectedScaleId  = voltScaleIds[voltIdx] or 0
    local expectedOffsetId = voltOffsetIds[voltIdx] or 0
    if expectedScaleId > 0 and pId == expectedScaleId then
      if edScale then edScale.value = readInt32(data, 7) end
      loadedSc = true
    elseif expectedOffsetId > 0 and pId == expectedOffsetId then
      if edOffset then edOffset.value = readInt32(data, 7) end
      loadedOff = true
    end
  end
end

local function drawButton(x, y, w, h, label, bgColor)
  lcd.drawFilledRectangle(x, y, w, h, bgColor)
  lcd.drawRectangle(x, y, w, h, WHITE)
  lcd.drawText(x + 6, y + 6, label, SMLSIZE + WHITE)
end

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

local function drawHelpBox(isCurrent)
  lcd.drawText(246, 50, string.format("2-Punkt Anleitung (%s):", inputNames[voltIdx]), SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
  if isCurrent then
    lcd.drawText(246, 66,  "1. Motor AUS -> Soll=0.00A -> 'P1'.", SMLSIZE + WHITE)
    lcd.drawText(246, 81,  "2. Halbgas -> Wattmeter ablesen.", SMLSIZE + WHITE)
    lcd.drawText(246, 96,  "3. Last-Soll setzen -> 'P2 Abgl.'.", SMLSIZE + WHITE)
    lcd.drawText(246, 113, "Scale & Offset sind auch direkt", SMLSIZE + LIGHTGREY)
    lcd.drawText(246, 127, "von Hand editierbar!", SMLSIZE + LIGHTGREY)
    lcd.drawText(246, 144, "Danach Tab 'Befehle' -> Save!", SMLSIZE + DARK_GREEN)
  else
    lcd.drawText(246, 66,  "1. Akku halb leer -> Soll -> 'P1'.", SMLSIZE + WHITE)
    lcd.drawText(246, 81,  "2. Akku voll -> Soll -> 'P2 Abgl.'.", SMLSIZE + WHITE)
    lcd.drawText(246, 96,  "   (Ohne P1 = 1-Punkt nur Scale)", SMLSIZE + LIGHTGREY)
    lcd.drawText(246, 113, "Tipp 6S: Erst alle 6 Zellen bei P1,", SMLSIZE + WHITE)
    lcd.drawText(246, 127, "dann alle 6 bei P2 abgleichen!", SMLSIZE + WHITE)
    lcd.drawText(246, 144, "Danach Tab 'Befehle' -> Save!", SMLSIZE + DARK_GREEN)
  end
end

function scr.draw()
  if (not loadedSc or not loadedOff) and (getTime() - lastVoltReq) > 80 then
    lastVoltReq = getTime()
    if not loadedSc and (voltScaleIds[voltIdx] or 0) > 0 then
      ctx.sendSubCmd(0x05, { voltScaleIds[voltIdx] })
    end
    if not loadedOff and (voltOffsetIds[voltIdx] or 0) > 0 then
      ctx.sendSubCmd(0x05, { voltOffsetIds[voltIdx] })
    end
  end
  local st        = ensureSlotState(voltIdx)
  local istVal    = getLiveSensorValue(st.sensorIdx)
  local sollVal   = edTarget.value / 100.0
  local diffVal   = istVal - sollVal
  local sName     = sensorList[st.sensorIdx] or "RxBt"
  local isCurrent = (sName == "Curr")
  local unitTxt   = isCurrent and "A" or "V"
  local ready     = loadedSc and loadedOff

  -- Linke Seite: 5 Eingabezeilen mit sauberem Abstand ab Zeile 2
  if selInput  then selInput:draw(6, 30, 226, 20, focusRow == 1) end
  if selSensor then selSensor:draw(6, 58, 226, 20, focusRow == 2) end
  if edTarget  then edTarget:draw(6, 82, focusRow == 3, nil) end
  if edScale   then edScale:draw(6, 124, focusRow == 4, not loadedSc and "Lade..." or nil) end
  if edOffset  then edOffset:draw(6, 166, focusRow == 5, not loadedOff and "Lade..." or nil) end

  -- Unten Links: 3 Buttons entsprechend tiefer
  drawButton(6,   210, 110, 26, st.p1Set and "P1: Neu setzen" or "P1: Tief/Null", st.p1Set and SEL_BLUE or ORANGE)
  drawButton(122, 210, 110, 26, "P2 -> Abgleich", DARK_GREEN)
  drawButton(6,   240, 226, 24, "Scale & Offset manuell senden", ready and SEL_BLUE or (COLOR_THEME_SECONDARY1 or DARKGREY))

  -- Rechte Seite: Live-Box + 6S Zellenanzeige + P1 Status
  lcd.drawRectangle(242, 30, 236, 166, GREY)
  lcd.drawText(248, 34, string.format("Abgleich (%s):", sName), SMLSIZE + (COLOR_THEME_WARNING or YELLOW))

  -- Zellen-Umschalter [6S] (nur bei Spannung) & Hilfe [?]
  if not isCurrent then
    lcd.drawFilledRectangle(412, 32, 32, 18, SEL_BLUE)
    lcd.drawRectangle(412, 32, 32, 18, WHITE)
    lcd.drawText(418, 32, cellCount .. "S", SMLSIZE + WHITE)
  end

  lcd.drawFilledRectangle(448, 32, 26, 18, showHelp and SEL_BLUE or (COLOR_THEME_SECONDARY1 or DARKGREY))
  lcd.drawRectangle(448, 32, 26, 18, WHITE)
  lcd.drawText(455, 32, showHelp and "X" or "?", SMLSIZE + WHITE)

  if showHelp then
    drawHelpBox(isCurrent)
  else
    lcd.drawText(248, 53, string.format("Telemetrie Ist:  %.2f %s", istVal, unitTxt), BOLD + DARK_GREEN)
    lcd.drawText(248, 71, string.format("Messgeraet Soll: %.2f %s", sollVal, unitTxt), SMLSIZE + WHITE)

    local diffCol = (math.abs(diffVal) <= 0.05) and DARK_GREEN or ORANGE
    lcd.drawText(248, 89, string.format("Abweichung:     %+.2f %s", diffVal, unitTxt), SMLSIZE + diffCol)

    -- Zellen-Vorschau bei Spannung (z.B. 6S -> V/Zelle)
    if not isCurrent and cellCount >= 1 then
      local istCell  = istVal / cellCount
      local sollCell = sollVal / cellCount
      lcd.drawText(248, 110, string.format("%dS Zelle: Ist %.2fV | Soll %.2fV", cellCount, istCell, sollCell), SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
    else
      lcd.drawText(248, 110, string.format("Scale: %.3f | Offset: %d mV", edScale.value / 1000.0, edOffset.value), SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
    end

    -- Status Punkt 1 (fuer 2-Punkt-Kalibrierung)
    lcd.drawLine(246, 130, 474, 130, SOLID, GREY)
    if st.p1Set then
      lcd.drawText(248, 134, string.format("P1 gespeichert: Soll %.2f %s", st.p1Soll, unitTxt), SMLSIZE + DARK_GREEN)
      lcd.drawText(248, 150, string.format("P1 ADC-Rohwert: %.0f mV", st.p1RawMv), SMLSIZE + LIGHTGREY)
    else
      lcd.drawText(248, 134, "P1: Nicht gesetzt (1-Punkt)", SMLSIZE + LIGHTGREY)
      lcd.drawText(248, 150, "Tipp: Erst P1, dann P2 messen", SMLSIZE + WHITE)
    end
    lcd.drawText(248, 168, "Danach Tab 'Befehle' -> Save!", SMLSIZE + WHITE)
  end
end

function scr.handleInput(event, ts)
  local st     = ensureSlotState(voltIdx)
  local sName  = sensorList[st.sensorIdx] or "RxBt"
  local isCurr = (sName == "Curr")

  if selInput then
    local handled, gotFocus = selInput:handleInput(6, 30, 226, 20, event, ts, focusRow == 1)
    if gotFocus then focusRow = 1 end
    if handled then return end
  end

  if selSensor then
    local handled, gotFocus = selSensor:handleInput(6, 58, 226, 20, event, ts, focusRow == 2)
    if gotFocus then focusRow = 2 end
    if handled then return end
  end

  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 444, 30, 32, 24) then
      showHelp = not showHelp
    elseif not isCurr and isTapped(ts, 408, 30, 38, 24) then
      cellCount = (cellCount % 8) + 1 -- 1S .. 8S durchschalten
    elseif isTapped(ts, 6, 92, 226, 28) then
      focusRow = 3
    elseif isTapped(ts, 6, 134, 226, 28) then
      focusRow = 4
    elseif isTapped(ts, 6, 176, 226, 28) then
      focusRow = 5
    elseif isTapped(ts, 6, 210, 110, 26) then
      capturePoint1()
    elseif isTapped(ts, 122, 210, 110, 26) then
      calibratePoint2AndSend()
    elseif isTapped(ts, 6, 240, 226, 24) and loadedSc and loadedOff then
      sendScaleAndOffset(edScale.value, edOffset.value)
      ctx.addLog(string.format("%s manuell gesendet!", inputNames[voltIdx]))
    end
  end

  if edTarget and edTarget:handleInput(6, 82, event, ts, focusRow == 3) then return end
  if loadedSc and edScale and edScale:handleInput(6, 124, event, ts, focusRow == 4) then return end
  if loadedOff and edOffset and edOffset:handleInput(6, 166, event, ts, focusRow == 5) then return end

  if event == EVT_ENTER_BREAK then
    focusRow = (focusRow % 5) + 1
  end
end



return scr
