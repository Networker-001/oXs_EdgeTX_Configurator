-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_cal_volt.lua
local ctx = ...
local scr = {}

local DARK_GREEN = lcd.RGB(0, 115, 45)
local SEL_BLUE   = lcd.RGB(0, 95, 175)

local voltIdx   = 1
local focusRow  = 3 -- 1 = Eingang, 2 = Sensor, 3 = Soll-Wert, 4 = Scale-Faktor
local curOffset = 0
local loaded    = false
local showHelp  = false

local selInput  = nil
local selSensor = nil
local edTarget  = nil
local edScale   = nil

local inputNames    = { "Volt 1", "Volt 2", "Volt 3", "Volt 4" }
local voltScaleIds  = { 34, 35, 36, 37 }
local voltOffsetIds = { 38, 39, 40, 41 }
local sensorList    = { "RxBt", "Vfas", "A3", "A4", "Curr", "Bat%", "Cels", "Alt" }

local slotState = {
  { sensorIdx = 1, targetCenti = 1260, touched = false }, -- 12.60 V
  { sensorIdx = 5, targetCenti = 500,  touched = false }, -- 5.00 A
  { sensorIdx = 3, targetCenti = 500,  touched = false }, -- 5.00 V
  { sensorIdx = 4, targetCenti = 500,  touched = false }  -- 5.00 V
}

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

local function syncTargetWithSensor(forceSync)
  local st = slotState[voltIdx]
  local sName = sensorList[st.sensorIdx] or "RxBt"
  local liveVal = getLiveSensorValue(st.sensorIdx)

  if sName == "Curr" then
    if liveVal > 0.5 and (forceSync or not st.touched) then
      st.targetCenti = math.floor((liveVal * 100.0) + 0.5)
    elseif forceSync or not st.touched then
      st.targetCenti = 500
    end
  elseif liveVal > 0.1 and (forceSync or not st.touched) then
    local rounded = math.floor((liveVal * 100.0) + 0.5)
    if rounded >= 10 and rounded <= 6000 then
      st.targetCenti = rounded
    end
  end

  if selSensor then
    selSensor.index = st.sensorIdx
  end

  if edTarget then
    edTarget:configure({
      label = (sName == "Curr") and "1. Last-Soll" or "1. Akku-Soll",
      unit  = (sName == "Curr") and "A" or "V",
      value = st.targetCenti
    })
  end
end

local function requestVoltParams()
  local sId = voltScaleIds[voltIdx] or 0
  local oId = voltOffsetIds[voltIdx] or 0
  loaded = false
  if sId > 0 then ctx.sendSubCmd(0x05, { sId }) end
  if oId > 0 then ctx.sendSubCmd(0x05, { oId }) end
end

local function sendVoltScale(newScale)
  local sId = voltScaleIds[voltIdx] or 0
  if sId <= 0 then return end
  local b1, b2, b3, b4 = writeInt32(newScale)
  ctx.sendSubCmd(0x07, { sId, b1, b2, b3, b4 })
end

local function zeroCurrentOffset()
  local oId = voltOffsetIds[voltIdx] or 0
  if oId <= 0 or not loaded or not edScale then
    ctx.addLog("ERR: Daten noch nicht geladen!")
    return
  end
  local st = slotState[voltIdx]
  local istAmp = getLiveSensorValue(st.sensorIdx)
  local scaleF = (edScale.value ~= 0) and (edScale.value / 1000.0) or 1.0
  local deltaMv = math.floor(((istAmp * 1000.0) / scaleF) + 0.5)
  curOffset = curOffset + deltaMv
  local b1, b2, b3, b4 = writeInt32(curOffset)
  ctx.sendSubCmd(0x07, { oId, b1, b2, b3, b4 })
  ctx.addLog("Nullpunkt Offset=" .. tostring(curOffset) .. "mV")
end

local function autoCalibrateAndSend()
  local st = slotState[voltIdx]
  local istVal = getLiveSensorValue(st.sensorIdx)
  if not loaded or not edScale or not edTarget then
    ctx.addLog("ERR: Scale noch nicht geladen!")
    return
  end
  if istVal <= 0.05 then
    ctx.addLog("ERR: Ist-Wert zu klein (<=0.05)")
    return
  end

  local sollVal = edTarget.value / 100.0
  local newScale = math.floor((edScale.value * (sollVal / istVal)) + 0.5)
  edScale.value = newScale
  sendVoltScale(newScale)
end

function scr.init()
  voltIdx = 1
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
    index    = slotState[voltIdx].sensorIdx,
    formatFn = function(sName, idx, cnt)
      return string.format("Sensor (%d/%d): %s", idx, cnt, sName)
    end,
    onChange = function(idx)
      local st = slotState[voltIdx]
      st.sensorIdx = idx
      st.touched = false
      syncTargetWithSensor(true)
    end
  })

  edTarget = ctx.NumEditor.new({
    label    = "1. Akku-Soll",
    value    = 1260,
    min      = 10,
    max      = 6000,
    scale    = 100,
    unit     = "V",
    onChange = function(v)
      slotState[voltIdx].targetCenti = v
      slotState[voltIdx].touched = true
    end
  })

  edScale = ctx.NumEditor.new({
    label = "2. Teiler-Faktor",
    value = 1000,
    min   = 1,
    max   = 100000,
    scale = 1000,
    unit  = ""
  })

  syncTargetWithSensor(false)
  requestVoltParams()
end
function scr.onMessage(subCmd, data)
  if subCmd == 0x06 and #data >= 20 then
    local idxId = 5
    local pId = data[idxId]
    local expectedScaleId  = voltScaleIds[voltIdx] or 0
    local expectedOffsetId = voltOffsetIds[voltIdx] or 0
    if expectedScaleId > 0 and pId == expectedScaleId then
      local sc = readInt32(data, 7)
      if edScale then edScale.value = sc end
      loaded = true
    elseif expectedOffsetId > 0 and pId == expectedOffsetId then
      curOffset = readInt32(data, 7)
    end
  end
end

local function drawButton(x, y, w, h, label, bgColor)
  lcd.drawFilledRectangle(x, y, w, h, bgColor)
  lcd.drawRectangle(x, y, w, h, WHITE)
  lcd.drawText(x + 8, y + 6, label, SMLSIZE + WHITE)
end

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

local function drawHelpBox(isCurrent)
  lcd.drawText(246, 52, "Anleitung (" .. inputNames[voltIdx] .. "):", SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
  if isCurrent then
    lcd.drawText(246, 68,  "1. Motor AUS (Nullstrom).", SMLSIZE + WHITE)
    lcd.drawText(246, 84,  "2. 'Strom-Nullpunkt' druecken.", SMLSIZE + WHITE)
    lcd.drawText(246, 100, "3. Halbgas -> Wattmeter lesen.", SMLSIZE + WHITE)
    lcd.drawText(246, 116, "4. Last-Soll setzen & Abgleich.", SMLSIZE + WHITE)
    lcd.drawText(246, 134, "Danach Tab 'Befehle' -> Save!", SMLSIZE + DARK_GREEN)
  else
    lcd.drawText(246, 68,  "1. Multimeter direkt am Akku", SMLSIZE + WHITE)
    lcd.drawText(246, 84,  "   (VOR Spannungsteiler) lesen.", SMLSIZE + WHITE)
    lcd.drawText(246, 100, "2. Wert oben als Soll setzen.", SMLSIZE + WHITE)
    lcd.drawText(246, 116, "3. 'Auto-Abgleich' druecken.", SMLSIZE + WHITE)
    lcd.drawText(246, 134, "Danach Tab 'Befehle' -> Save!", SMLSIZE + DARK_GREEN)
  end
end

function scr.draw()
  local st        = slotState[voltIdx]
  local istVal    = getLiveSensorValue(st.sensorIdx)
  local sollVal   = edTarget.value / 100.0
  local diffVal   = istVal - sollVal
  local sName     = sensorList[st.sensorIdx] or "RxBt"
  local isCurrent = (sName == "Curr")
  local unitTxt   = isCurrent and "A" or "V"

  -- 1. Eingang Volt 1..4 als SelectWidget
  if selInput then selInput:draw(6, 32, 226, 22, focusRow == 1) end

  -- 2. Telemetrie-Sensor als SelectWidget
  if selSensor then selSensor:draw(6, 58, 226, 22, focusRow == 2) end

  -- 3. Soll-Wert (NumEditor)
  if edTarget then edTarget:draw(6, 84, focusRow == 3, nil) end

  -- 4. Teiler-Faktor (NumEditor)
  local loadTxt = nil
  if not loaded then loadTxt = "Lade..." end
  if edScale then edScale:draw(6, 130, focusRow == 4, loadTxt) end

  -- Aktions-Buttons unten links
  drawButton(6, 180, 226, 32, "Auto-Abgleich & Senden", DARK_GREEN)
  if isCurrent then
    drawButton(6, 218, 226, 32, "Strom-Nullpunkt (0.00 A)", ORANGE)
  else
    drawButton(6, 218, 226, 32, "Teiler-Faktor senden", SEL_BLUE)
  end

  -- Rechte Seite oben: Live-Vergleichsbox mit [?] Hilfe-Button
  lcd.drawRectangle(242, 30, 236, 156, GREY)
  lcd.drawText(248, 34, "Abgleich (" .. sName .. "):", SMLSIZE + (COLOR_THEME_WARNING or YELLOW))

  lcd.drawFilledRectangle(448, 32, 26, 18, showHelp and SEL_BLUE or (COLOR_THEME_SECONDARY1 or DARKGREY))
  lcd.drawRectangle(448, 32, 26, 18, WHITE)
  lcd.drawText(455, 32, showHelp and "X" or "?", SMLSIZE + WHITE)

  if showHelp then
    drawHelpBox(isCurrent)
  else
    lcd.drawText(248, 54, string.format("Telemetrie Ist:  %.2f %s", istVal, unitTxt), BOLD + DARK_GREEN)
    lcd.drawText(248, 74, string.format("Messgeraet Soll: %.2f %s", sollVal, unitTxt), SMLSIZE + WHITE)

    local diffCol = (math.abs(diffVal) <= 0.05) and DARK_GREEN or ORANGE
    lcd.drawText(248, 94, string.format("Abweichung:     %+.2f %s", diffVal, unitTxt), SMLSIZE + diffCol)

    if isCurrent then
      lcd.drawText(248, 118, string.format("Offset: %d mV | Scale: %.3f", curOffset, edScale.value / 1000.0), SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
    elseif loaded and istVal > 0.05 then
      local previewScale = math.floor((edScale.value * (sollVal / istVal)) + 0.5)
      lcd.drawText(248, 118, string.format("Neuer Teiler-Faktor: %.3f", previewScale / 1000.0), SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
    end

    lcd.drawText(248, 142, "Tippe auf [?] fuer Anleitung", SMLSIZE + WHITE)
    lcd.drawText(248, 158, "Messpunkt: Direkt am Akku", SMLSIZE + WHITE)
  end
end

function scr.handleInput(event, ts)
  local st     = slotState[voltIdx]
  local sName  = sensorList[st.sensorIdx] or "RxBt"
  local isCurr = (sName == "Curr")

  if selInput then
    local handled, gotFocus = selInput:handleInput(6, 32, 226, 22, event, ts, focusRow == 1)
    if gotFocus then focusRow = 1 end
    if handled then return end
  end

  if selSensor then
    local handled, gotFocus = selSensor:handleInput(6, 58, 226, 22, event, ts, focusRow == 2)
    if gotFocus then focusRow = 2 end
    if handled then return end
  end

  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 444, 30, 32, 24) then
      showHelp = not showHelp
    elseif isTapped(ts, 6, 98, 226, 28) then
      focusRow = 3
    elseif isTapped(ts, 6, 144, 226, 28) then
      focusRow = 4
    elseif isTapped(ts, 6, 180, 226, 32) then
      autoCalibrateAndSend()
    elseif isTapped(ts, 6, 218, 226, 32) and loaded then
      if isCurr then zeroCurrentOffset() else sendVoltScale(edScale.value) end
    end
  end

  if edTarget and edTarget:handleInput(6, 84, event, ts, focusRow == 3) then return end
  if loaded and edScale and edScale:handleInput(6, 130, event, ts, focusRow == 4) then return end

  if event == EVT_ENTER_BREAK then
    focusRow = (focusRow % 4) + 1
  end
end

return scr
