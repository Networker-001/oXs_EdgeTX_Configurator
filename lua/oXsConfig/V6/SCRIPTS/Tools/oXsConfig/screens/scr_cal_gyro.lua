-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_cal_gyro.lua
local ctx = ...
local scr = {}

local L = (ctx.lang and ctx.lang.gyro) or {}

local poseIdx     = 1     -- 1..6 fuer die 6 Lagen
local pendingPose = 0     -- Merkt sich, welche Lage gerade gemessen wird
local focusRow    = 1     -- 1=Horiz, 2=Vert, 3=Gyro0, 4=Lage, 5=Messen, 6=Abschliessen, 7=Reset
local showHelp    = false
local measured    = { false, false, false, false, false, false }
local statusText  = L.status_ready or "Bereit zur Kalibrierung"
local statusOk    = true

local DARK_GREEN  = lcd.RGB(0, 115, 45)
local SEL_BLUE    = lcd.RGB(0, 95, 175)

local selPose     = nil

local rollId, rollUnit = nil, 0
local pitchId, pitchUnit = nil, 0
local lastAttTime = 0
local cachedRoll, cachedPitch = 0, 0

local poses = {
  {
    id = 1,
    name  = L.pose1_name  or "1: Normal (Waagerecht)",
    short = L.pose1_short or "1: Normal",
    hint  = L.pose1_hint  or "Modell normal auf Tisch."
  },
  {
    id = 2,
    name  = L.pose2_name  or "2: Rueckenlage (Kopf)",
    short = L.pose2_short or "2: Ruecken",
    hint  = L.pose2_hint  or "Modell 180 Grad auf Ruecken."
  },
  {
    id = 3,
    name  = L.pose3_name  or "3: Linke Flaeche unten",
    short = L.pose3_short or "3: Links",
    hint  = L.pose3_hint  or "Linke Flaeche senkrecht."
  },
  {
    id = 4,
    name  = L.pose4_name  or "4: Rechte Flaeche unten",
    short = L.pose4_short or "4: Rechts",
    hint  = L.pose4_hint  or "Rechte Flaeche senkrecht."
  },
  {
    id = 5,
    name  = L.pose5_name  or "5: Nase nach oben",
    short = L.pose5_short or "5: Nase hoch",
    hint  = L.pose5_hint  or "Rumpf senkrecht, Nase oben."
  },
  {
    id = 6,
    name  = L.pose6_name  or "6: Nase nach unten",
    short = L.pose6_short or "6: Nase runter",
    hint  = L.pose6_hint  or "Rumpf senkrecht, Nase unten."
  }
}

local function findSensorId(names)
  for i = 1, #names do
    local info = getFieldInfo(names[i])
    if info then return info.id, info.unit end
  end
  return nil, 0
end

local function getAttitudeDeg()
  local now = getTime()
  if (now - lastAttTime) < 25 then
    return cachedRoll, cachedPitch
  end
  lastAttTime = now

  local r = rollId and (tonumber(getValue(rollId)) or 0) or 0
  local p = pitchId and (tonumber(getValue(pitchId)) or 0) or 0
  if rollUnit ~= 20 and math.abs(r) <= 3.2 then r = r * 57.2958 end
  if pitchUnit ~= 20 and math.abs(p) <= 3.2 then p = p * 57.2958 end

  cachedRoll, cachedPitch = r, p
  return r, p
end

local function drawButton(x, y, w, h, label, bgColor, isFocused)
  lcd.drawFilledRectangle(x, y, w, h, bgColor)
  lcd.drawRectangle(x, y, w, h, isFocused and (COLOR_THEME_WARNING or YELLOW) or WHITE)
  lcd.drawText(x + 6, y + 6, label, SMLSIZE + WHITE)
end

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

local function drawPoseDiagram(cx, cy, idx)
  if idx == 1 then
    lcd.drawLine(cx - 32, cy, cx + 32, cy, SOLID, DARK_GREEN)
    lcd.drawLine(cx, cy, cx, cy - 14, SOLID, DARK_GREEN)
    lcd.drawFilledCircle(cx, cy, 4, YELLOW)
  elseif idx == 2 then
    lcd.drawLine(cx - 32, cy, cx + 32, cy, SOLID, ORANGE)
    lcd.drawLine(cx, cy, cx, cy + 14, SOLID, ORANGE)
    lcd.drawFilledCircle(cx, cy, 4, YELLOW)
  elseif idx == 3 then
    lcd.drawLine(cx, cy - 22, cx, cy + 22, SOLID, DARK_GREEN)
    lcd.drawLine(cx, cy, cx + 12, cy, SOLID, DARK_GREEN)
    lcd.drawFilledCircle(cx, cy, 4, YELLOW)
  elseif idx == 4 then
    lcd.drawLine(cx, cy - 22, cx, cy + 22, SOLID, DARK_GREEN)
    lcd.drawLine(cx, cy, cx - 12, cy, SOLID, DARK_GREEN)
    lcd.drawFilledCircle(cx, cy, 4, YELLOW)
  elseif idx == 5 then
    lcd.drawLine(cx, cy - 20, cx, cy + 20, SOLID, BLUE)
    lcd.drawLine(cx, cy - 20, cx - 8, cy - 8, SOLID, BLUE)
    lcd.drawLine(cx, cy - 20, cx + 8, cy - 8, SOLID, BLUE)
  elseif idx == 6 then
    lcd.drawLine(cx, cy - 20, cx, cy + 20, SOLID, RED)
    lcd.drawLine(cx, cy + 20, cx - 8, cy + 8, SOLID, RED)
    lcd.drawLine(cx, cy + 20, cx + 8, cy + 8, SOLID, RED)
  end
end

local function drawHelpBox()
  lcd.drawText(246, 52,  L.help_title or "Anleitung Gyro-Kalibrierung:", SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
  lcd.drawText(246, 68,  L.help_1     or "1. Horiz, Vert & Gyro0 druecken.", SMLSIZE + WHITE)
  lcd.drawText(246, 84,  L.help_2     or "2. Alle 6 Lagen ruhig messen.", SMLSIZE + WHITE)
  lcd.drawText(246, 100, L.help_3     or "3. Verwackelt? Kaestchen 1-6", SMLSIZE + WHITE)
  lcd.drawText(246, 116, L.help_4     or "   tippen oder 'Reset' nutzen.", SMLSIZE + WHITE)
  lcd.drawText(246, 134, L.help_5     or "4. 'Abschliessen' -> Tab Befehle", SMLSIZE + YELLOW)
  lcd.drawText(246, 150, L.help_6     or "   und 'Save Config' ausfuehren!", SMLSIZE + YELLOW)
end

local function resetSixPose()
  for i = 1, 6 do measured[i] = false end
  poseIdx = 1
  if selPose then selPose.index = 1 end
  pendingPose = 0
  statusOk = true
  statusText = L.status_reset or "6-Lagen verworfen (Reset)"
  ctx.sendSubCmd(0x08, { 0x15 })
end

local function triggerAction(row)
  if row == 1 then
    pendingPose = 0
    statusOk = true
    statusText = L.status_horiz or "Sende Horizontal-Cal..."
    ctx.sendSubCmd(0x08, { 0x10 })
  elseif row == 2 then
    pendingPose = 0
    statusOk = true
    statusText = L.status_vert or "Sende Vertikal-Cal..."
    ctx.sendSubCmd(0x08, { 0x13 })
  elseif row == 3 then
    pendingPose = 0
    statusOk = true
    statusText = L.status_gyro0 or "Sende Gyro-Nullpunkt..."
    ctx.sendSubCmd(0x08, { 0x14 })
  elseif row == 4 then
    poseIdx = (poseIdx % 6) + 1
    if selPose then selPose.index = poseIdx end
  elseif row == 5 then
    pendingPose = poseIdx
    statusOk = true
    statusText = string.format(L.status_meas_fmt or "Messe Lage %d/6...", poseIdx)
    ctx.sendSubCmd(0x08, { 0x11, poseIdx })
  elseif row == 6 then
    pendingPose = 0
    statusOk = true
    statusText = L.status_calc or "Berechne 6-Lagen..."
    ctx.sendSubCmd(0x08, { 0x12 })
  elseif row == 7 then
    resetSixPose()
  end
end

function scr.init()
  L           = (ctx.lang and ctx.lang.gyro) or L
  poseIdx     = 1
  pendingPose = 0
  focusRow    = 1
  showHelp    = false
  lastAttTime = 0
  rollId, rollUnit   = findSensorId({ "Roll", "Rol" })
  pitchId, pitchUnit = findSensorId({ "Ptch", "Pitch", "Nick" })

  selPose = ctx.SelectWidget.new({
    items    = poses,
    index    = poseIdx,
    formatFn = function(p)
      local stateTag = measured[p.id] and " [OK]" or ""
      return p.short .. stateTag
    end,
    onChange = function(idx)
      poseIdx = idx
    end
  })
end

function scr.onMessage(subCmd, data)
  if subCmd == 0x09 and #data >= 5 then
    local i5 = 5
    local statusCode = data[i5]

    local chars = {}
    local idx = 6
    while idx <= #data and data[idx] ~= 0 do
      chars[#chars + 1] = string.char(data[idx])
      idx = idx + 1
    end
    local msg = table.concat(chars)

    statusOk = (statusCode == 0)
    if msg ~= "" then statusText = msg end

    if statusCode == 0 and pendingPose >= 1 and pendingPose <= 6 then
      measured[pendingPose] = true
      local finishedPose = pendingPose
      pendingPose = 0
      if finishedPose < 6 then
        poseIdx = finishedPose + 1
        if selPose then selPose.index = poseIdx end
      end
    end
  end
end

function scr.draw()
  local curPose = poses[poseIdx]
  local rollDeg, pitchDeg = getAttitudeDeg()

  -- 1. Einbaulage & Gyro-Nullpunkt
  lcd.drawText(6, 30, L.sec1_title or "1. Einbaulage & Gyro-Null:", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))
  drawButton(6,   45, 72, 28, L.btn_horiz or "Horiz", DARK_GREEN, focusRow == 1)
  drawButton(83,  45, 72, 28, L.btn_vert  or "Vert",  DARK_GREEN, focusRow == 2)
  drawButton(160, 45, 72, 28, L.btn_gyro0 or "Gyro0", DARK_GREEN, focusRow == 3)

  -- 2. 6-Lagen-Assistent
  lcd.drawText(6, 80, L.sec2_title or "2. 6-Lagen-Kalibrierung:", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))
  if selPose then
    selPose.index = poseIdx
    selPose:draw(6, 95, 226, 26, focusRow == 4)
  end
  drawButton(6, 127, 226, 28, L.btn_measure or "Aktuelle Lage messen", DARK_GREEN, focusRow == 5)

  -- Zeile mit "Abschliessen" (links) und "Reset" (rechts)
  drawButton(6,   161, 152, 28, L.btn_finish or "Abschliessen", ORANGE, focusRow == 6)
  drawButton(164, 161, 68,  28, L.btn_reset  or "Reset",        RED,    focusRow == 7)

  -- Fortschritts-Kaestchen 1..6 unten links
  local doneCount = 0
  for i = 1, 6 do if measured[i] then doneCount = doneCount + 1 end end
  lcd.drawText(6, 198, string.format(L.progress_fmt or "Fortschritt (%d/6 - Tippen=Wahl):", doneCount), SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))

  for i = 1, 6 do
    local bx = 6 + (i - 1) * 38
    local col = measured[i] and DARK_GREEN or ((i == poseIdx) and SEL_BLUE or (COLOR_THEME_SECONDARY1 or DARKGREY))
    lcd.drawFilledRectangle(bx, 214, 34, 24, col)
    lcd.drawRectangle(bx, 214, 34, 24, (i == poseIdx) and YELLOW or WHITE)
    lcd.drawText(bx + 12, 218, tostring(i), SMLSIZE + WHITE)
  end

  -- Rechte Seite oben: Lageskizze + Live Roll/Pitch + Status-Rueckmeldung + [?] Hilfe
  lcd.drawRectangle(242, 30, 236, 156, GREY)
  local titleTxt = (focusRow == 1) and (L.title_1a or "1a: Horizontal (Tisch)")
    or ((focusRow == 2) and (L.title_1b or "1b: Vertikal (Nase)")
    or ((focusRow == 3) and (L.title_1c or "1c: Gyro-Nullpunkt") or curPose.name))
  lcd.drawText(248, 34, titleTxt, SMLSIZE + (COLOR_THEME_WARNING or YELLOW))

  lcd.drawFilledRectangle(448, 32, 26, 18, showHelp and SEL_BLUE or (COLOR_THEME_SECONDARY1 or DARKGREY))
  lcd.drawRectangle(448, 32, 26, 18, WHITE)
  lcd.drawText(455, 32, showHelp and "X" or "?", SMLSIZE + WHITE)

  if showHelp then
    drawHelpBox()
  else
    local diagIdx = (focusRow == 1) and 1 or ((focusRow == 2) and 5 or poseIdx)
    drawPoseDiagram(292, 84, diagIdx)

    local rCol = (math.abs(rollDeg) <= 2.0) and DARK_GREEN or WHITE
    local pCol = (math.abs(pitchDeg) <= 2.0) and DARK_GREEN or WHITE
    lcd.drawText(344, 60, string.format("Ro: %+5.1f", rollDeg), SMLSIZE + rCol)
    lcd.drawText(344, 80, string.format("Pi: %+5.1f", pitchDeg), SMLSIZE + pCol)
    lcd.drawText(344, 100, L.live_deg or "Live (Grad)", SMLSIZE + LIGHTGREY)

    local hintTxt = (focusRow == 1) and (L.hint_1a or "Modell waagerecht hinstellen.")
      or ((focusRow == 2) and (L.hint_1b or "Modell senkrecht, Nase oben!")
      or ((focusRow == 3) and (L.hint_1c or "Modell still halten -> Gyro0") or curPose.hint))
    lcd.drawText(248, 128, hintTxt, SMLSIZE + WHITE)

    lcd.drawText(248, 152, statusText, SMLSIZE + (statusOk and YELLOW or RED))
  end
end

function scr.handleInput(event, ts)
  if selPose then
    local handled, gotFocus = selPose:handleInput(6, 95, 226, 26, event, ts, focusRow == 4)
    if gotFocus then focusRow = 4 end
    if handled then return end
  end

  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 444, 30, 32, 24) then
      showHelp = not showHelp
    elseif isTapped(ts, 6, 45, 72, 28) then
      focusRow = 1
      triggerAction(1)
    elseif isTapped(ts, 83, 45, 72, 28) then
      focusRow = 2
      triggerAction(2)
    elseif isTapped(ts, 160, 45, 72, 28) then
      focusRow = 3
      triggerAction(3)
    elseif isTapped(ts, 6, 127, 226, 28) then
      focusRow = 5
      triggerAction(5)
    elseif isTapped(ts, 6, 161, 152, 28) then
      focusRow = 6
      triggerAction(6)
    elseif isTapped(ts, 164, 161, 68, 28) then
      focusRow = 7
      triggerAction(7)
    else
      for i = 1, 6 do
        local bx = 6 + (i - 1) * 38
        if isTapped(ts, bx, 214, 34, 24) then
          poseIdx = i
          if selPose then selPose.index = i end
          focusRow = 5
          break
        end
      end
    end
  end

  if event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST then
    focusRow = (focusRow % 7) + 1
  elseif event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST then
    focusRow = (focusRow - 2) % 7 + 1
  elseif event == EVT_ENTER_BREAK then
    triggerAction(focusRow)
  end
end

return scr
