-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_params.lua
local ctx = ...
local scr = {}

local L = (ctx.lang and ctx.lang.params) or {}

local DARK_GREEN = lcd.RGB(0, 115, 45)
local SEL_BLUE   = lcd.RGB(0, 95, 175)

local catIdx, filtered, selIdx, focusRow = 1, {}, 1, 2
local curParam = {
  loaded = false, id = 0, pType = 0,
  val = 0, minVal = 0, maxVal = 0, scale = 1, unit = ""
}

local editor   = nil
local selCat   = nil
local selParam = nil

-- Feste Auswahllisten fuer diskrete Parameter (Reihenfolge + Sprach-Lookup)
local enumOptions = {
    ["28"] = {
    { v = 255, t = "255 = Pin deaktiviert" },
    { v = 2,   t = "RP2040 GPIO 2 (SDA)" },
    { v = 6,   t = "RP2040 GPIO 6 (SDA)" },
    { v = 10,  t = "RP2040 GPIO 10 (SDA)" },
    { v = 14,  t = "RP2040 GPIO 14 (SDA)" },
    { v = 18,  t = "RP2040 GPIO 18 (SDA)" },
    { v = 22,  t = "RP2040 GPIO 22 (SDA)" },
    { v = 26,  t = "RP2040 GPIO 26 (SDA)" }
  },
  ["29"] = {
    { v = 255, t = "255 = Pin deaktiviert" },
    { v = 3,   t = "RP2040 GPIO 3 (SCL)" },
    { v = 7,   t = "RP2040 GPIO 7 (SCL)" },
    { v = 11,  t = "RP2040 GPIO 11 (SCL)" },
    { v = 15,  t = "RP2040 GPIO 15 (SCL)" },
    { v = 19,  t = "RP2040 GPIO 19 (SCL)" },
    { v = 23,  t = "RP2040 GPIO 23 (SCL)" },
    { v = 27,  t = "RP2040 GPIO 27 (SCL)" }
  },

  ["32"] = {
    { v = 67,  t = "'C' = CRSF / ELRS" },
    { v = 83,  t = "'S' = FrSky S.Port" },
    { v = 70,  t = "'F' = FrSky F.Port" },
    { v = 74,  t = "'J' = Jeti ExBus" },
    { v = 72,  t = "'H' = Graupner HoTT" },
    { v = 77,  t = "'M' = Multiplex MSB" },
    { v = 73,  t = "'I' = FlySky IBus" },
    { v = 88,  t = "'X' = Spektrum SRXL2" }
  },
  ["42"] = {
    { v = 85, t = "'U' = UBLOX GPS" },
    { v = 78, t = "'N' = NMEA GPS" },
    { v = 67, t = "'C' = CADIS GPS" }
  },
  ["44"] = {
    { v = 72, t = "'H' = Hold (Halten)" },
    { v = 67, t = "'C' = Custom (Festwerte)" }
  },
  ["53"] = {
    { v = 0, t = "0 = Normal (AUS)" },
    { v = 1, t = "1 = Invertiert (EIN)" }
  },
  ["57"] = {
    { v = 255, t = "255 = Kein ESC" },
    { v = 72,  t = "'H' = Hobbywing" },
    { v = 75,  t = "'K' = Kontronik" },
    { v = 74,  t = "'J' = Jeti" },
    { v = 67,  t = "'C' = Castle" },
    { v = 66,  t = "'B' = BLHeli / KISS" }
  },
  ["93"] = {
    { v = 1, t = "1 = Normal" },
    { v = 2, t = "2 = Mittel" },
    { v = 3, t = "3 = Stark" }
  },
  ["94"] = {
    { v = 1, t = "1 = Faktor x2" },
    { v = 2, t = "2 = Faktor x4" },
    { v = 3, t = "3 = Faktor x8" },
    { v = 4, t = "4 = Faktor x16" }
  },
  ["96"] = {
    { v = 0,  t = "0 = AUS" },
    { v = 1,  t = "1 = EIN" },
    { v = 78, t = "'N' = NEIN (AUS)" },
    { v = 89, t = "'Y' = JA (EIN)" }
  },
  ["115"] = {
    { v = 0, t = "0 = Aus" },
    { v = 1, t = "1 = LTM" },
    { v = 2, t = "2 = LTM SIM" },
    { v = 3, t = "3 = FRSKY" },
    { v = 4, t = "4 = FRSKY SIM" }
  },
  ["120"] = {
    { v = 0, t = "0 = Aus" },
    { v = 1, t = "1 = Ein" }
  },
  ["148"] = {
    { v = 0, t = "0 = Standard RP2040" },
    { v = 1, t = "1 = Pimoroni Servo 2040" }
  }

}

local voltExtPinOpts = {
  { v = 255, t = "255 = Pin deaktiviert" },
  { v = 200, t = "200 = Mux Sensor 1 (Ch0)" },
  { v = 201, t = "201 = Mux Sensor 2 (Ch1)" },
  { v = 202, t = "202 = Mux Sensor 3 (Ch2)" },
  { v = 203, t = "203 = Mux Sensor 4 (Ch3)" },
  { v = 204, t = "204 = Mux Sensor 5 (Ch4)" },
  { v = 205, t = "205 = Mux Sensor 6 (Ch5)" },
  { v = 206, t = "206 = Mux Board-Volt (Ch6)" },
  { v = 207, t = "207 = Mux Servo-Curr (Ch7)" },
  { v = 26,  t = "26 = Direkt ADC0 (A0)" },
  { v = 27,  t = "27 = Direkt ADC1 (A1)" },
  { v = 28,  t = "28 = Direkt ADC2 (A2)" },
  { v = 29,  t = "29 = Direkt ADC3 (GP29)" }
}
for id = 124, 131 do
  enumOptions[tostring(id)] = voltExtPinOpts
end


local function isPinParam(id)
  if (id >= 2 and id <= 31) or (id >= 99 and id <= 102) or (id >= 112 and id <= 114) or (id >= 124 and id <= 131) then
    return true
  end
  return (id == 54 or id == 56 or id == 116)
end



local function isChannelParam(id)
  return (id == 52 or (id >= 59 and id <= 62))
end

local function formatCompactLeft(rawVal)
  local id = curParam.id
  local s = ctx.NumEditor.formatRaw(rawVal, curParam.scale, curParam.unit)
  if (id == 32 or id == 42 or id == 44 or id == 57) and rawVal >= 65 and rawVal <= 90 then
    return s .. " ('" .. string.char(rawVal) .. "')"
  elseif (rawVal == 78 or rawVal == 89) and not isPinParam(id) and not isChannelParam(id) then
    return s .. " ('" .. string.char(rawVal) .. "')"
  end
  return s
end

local function getValueHint(id, pType, rawVal)
local key = tostring(id)
local langEnum = L["enum_" .. key]
if langEnum and langEnum[tostring(rawVal)] then
  return langEnum[tostring(rawVal)]
end


  local opts = enumOptions[key]
  if opts then
    for i = 1, #opts do
      if opts[i].v == rawVal then return opts[i].t end
    end
  end

  if rawVal == 89 and id ~= 32 and id ~= 57 and not isPinParam(id) then
    return L.hint_yes or "'Y' = JA (Aktiv)"
  elseif rawVal == 78 and id ~= 32 and id ~= 57 and not isPinParam(id) then
    return L.hint_no or "'N' = NEIN (Aus)"
  elseif pType == 5 then
    return (rawVal > 0) and (L.hint_on or "Status: EIN (1)") or (L.hint_off or "Status: AUS (0)")
  elseif isPinParam(id) then
    return (rawVal == 255) and (L.hint_pin_off or "255 = Pin deaktiviert") or string.format(L.hint_pin_fmt or "RP2040 GPIO %d", rawVal)
  elseif isChannelParam(id) then
    return (rawVal == 255) and (L.hint_ch_off or "255 = Kein Kanal") or string.format(L.hint_ch_fmt or "RC-Kanal %d", rawVal)
  elseif rawVal == 255 then
    return L.hint_disabled or "255 = Deaktiviert"
  end
  return ""
end

local function discreteStepFn(dir, val)
  local id = curParam.id
  local opts = enumOptions[tostring(id)]
  if opts then
    if (id == 96 or id == 120) and (val == 78 or val == 89) then
      return (val == 89) and 78 or 89
    elseif (id == 96 or id == 120) and (val == 0 or val == 1) then
      return (val == 1) and 0 or 1
    end

    local curIdx = 1
    for i = 1, #opts do
      if opts[i].v == val then curIdx = i; break end
    end
    local nextIdx = curIdx + dir
    if nextIdx < 1 then nextIdx = #opts end
    if nextIdx > #opts then nextIdx = 1 end
    return opts[nextIdx].v
  end

  if curParam.pType == 5 then
    return (val == 0) and 1 or 0
  end

  if isPinParam(id) then
    if dir > 0 then
      if val == 255 then return 0 elseif val >= 29 then return 255 else return val + 1 end
    else
      if val == 255 then return 29 elseif val <= 0 then return 255 else return val - 1 end
    end
  end

  if isChannelParam(id) then
    if dir > 0 then
      if val == 255 then return 1 elseif val >= 16 then return 255 else return val + 1 end
    else
      if val == 255 then return 16 elseif val <= 1 then return 255 else return val - 1 end
    end
  end
  return val
end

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

local lastParamReq = 0

local function requestSelectedParam()
  local item = filtered[selIdx]
  if not item then return end
  curParam.loaded = false
  curParam.id = item.id
  lastParamReq = getTime()
  ctx.sendSubCmd(0x05, { item.id })
end

local function sendEditedParam()
  if not curParam.loaded or not editor then return end
  local b1, b2, b3, b4 = writeInt32(editor.value)
  ctx.sendSubCmd(0x07, { curParam.id, b1, b2, b3, b4 })
end

local function applyCategoryFilter()
  local allName = L.cat_all or "Alle"
  local activeCat = ctx.categories[catIdx] or allName
  filtered = {}
  for i = 1, #ctx.params do
    local p = ctx.params[i]
    if activeCat == allName or activeCat == "Alle" or p.cat == activeCat then
      filtered[#filtered + 1] = p
    end
  end
  selIdx = 1
  if selParam then
    selParam:setItems(filtered, 1)
  end
  requestSelectedParam()
end

function scr.init()
  L = (ctx.lang and ctx.lang.params) or L
  catIdx = 1
  focusRow = 2

  selCat = ctx.SelectWidget.new({
    items    = ctx.categories,
    index    = catIdx,
    formatFn = function(cat, idx, cnt)
      return string.format("%s (%d/%d)", cat, idx, cnt)
    end,
    onChange = function(idx)
      catIdx = idx
      applyCategoryFilter()
    end
  })

  selParam = ctx.SelectWidget.new({
    items    = {},
    index    = 1,
    formatFn = function(item)
      return string.format("#%d %s", item.id, item.name)
    end,
    onChange = function(idx)
      selIdx = idx
      requestSelectedParam()
    end
  })

  editor = ctx.NumEditor.new({
    label    = L.editor_label or "Neuer Wert",
    formatFn = formatCompactLeft
  })

  applyCategoryFilter()
end

function scr.onMessage(subCmd, data)
  if subCmd == 0x06 and #data >= 20 then
    local p1, p2, s1, s2 = 5, 6, 19, 20
    local scale = (data[s1] * 256) + data[s2]
    if scale == 0 then scale = 1 end

    local uChars, idx = {}, 21
    while idx <= #data and data[idx] ~= 0 do
      uChars[#uChars + 1] = string.char(data[idx])
      idx = idx + 1
    end

    local pId   = data[p1]
    if pId ~= curParam.id then return end
    local pType = data[p2]
    local val   = readInt32(data, 7)
    local minV  = readInt32(data, 11)
    local maxV  = readInt32(data, 15)

    curParam.loaded = true
    curParam.id     = pId
    curParam.pType  = pType
    curParam.val    = val
    curParam.minVal = minV
    curParam.maxVal = maxV
    curParam.scale  = scale
    curParam.unit   = table.concat(uChars)

    local isDisc = (enumOptions[tostring(pId)] ~= nil) or (pType == 5) or isPinParam(pId) or isChannelParam(pId)
    editor:configure({
      value      = val,
      min        = minV,
      max        = maxV,
      scale      = scale,
      unit       = curParam.unit,
      isDiscrete = isDisc,
      stepFn     = isDisc and discreteStepFn or nil
    })
    if not isDisc then editor.stepFn = nil end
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

function scr.draw()
  local item = filtered[selIdx]

  if not curParam.loaded and curParam.id > 0 and (getTime() - lastParamReq) > 80 then
    lastParamReq = getTime()
    ctx.sendSubCmd(0x05, { curParam.id })
  end

  lcd.drawText(6, 32, L.cat_label or "Kategorie:", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))
  if selCat then selCat:draw(6, 47, 226, 26, focusRow == 1) end

  lcd.drawText(6, 78, string.format(L.param_fmt or "Parameter (%d/%d):", selIdx, #filtered), SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))
  if selParam then selParam:draw(6, 93, 226, 28, focusRow == 2) end

  local loadTxt = nil
  if not curParam.loaded then loadTxt = L.loading or "Lade..." end
  if editor then editor:draw(6, 128, focusRow == 3, loadTxt) end

  drawButton(6, 186, 108, 34, L.btn_fetch or "Abrufen", SEL_BLUE)
  local changed = curParam.loaded and (editor.value ~= curParam.val)
  drawButton(124, 186, 108, 34, L.btn_send or "Senden", changed and DARK_GREEN or (COLOR_THEME_SECONDARY1 or DARKGREY))

  lcd.drawText(6, 234, L.tip_1 or "Tipp: Danach im Tab 'Befehle'", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))
  lcd.drawText(6, 248, L.tip_2 or "'Save Config' ausfuehren!", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))

  -- Rechte Seite oben: Details
  lcd.drawRectangle(242, 30, 236, 156, GREY)
  lcd.drawText(248, 34, L.detail_title or "Parameter-Details:", SMLSIZE + (COLOR_THEME_WARNING or YELLOW))

  if item and curParam.loaded then
    lcd.drawText(248, 52, "ID: " .. item.id .. "  [" .. item.cat .. "]", SMLSIZE + WHITE)
    lcd.drawText(248, 68, item.name, BOLD + WHITE)
    lcd.drawText(248, 88, (L.cur_prefix or "Aktuell: ") .. ctx.NumEditor.formatRaw(curParam.val, curParam.scale, curParam.unit), BOLD + DARK_GREEN)

    local hint = getValueHint(curParam.id, curParam.pType, editor.value)
    if hint ~= "" then
      lcd.drawText(248, 110, hint, SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
    end

    if enumOptions[tostring(curParam.id)] then
      lcd.drawText(248, 138, L.mode_enum or "Modus: Feste Auswahl-Liste", SMLSIZE + WHITE)
    elseif isPinParam(curParam.id) then
      lcd.drawText(248, 138, L.range_pin or "Bereich: GPIO 0..29 / 255", SMLSIZE + WHITE)
    elseif isChannelParam(curParam.id) then
      lcd.drawText(248, 138, L.range_ch or "Bereich: Kanal 1..16 / 255", SMLSIZE + WHITE)
    else
      lcd.drawText(248, 138, (L.min_prefix or "Min: ") .. ctx.NumEditor.formatRaw(curParam.minVal, curParam.scale, ""), SMLSIZE + WHITE)
      lcd.drawText(248, 154, (L.max_prefix or "Max: ") .. ctx.NumEditor.formatRaw(curParam.maxVal, curParam.scale, ""), SMLSIZE + WHITE)
    end
  else
    lcd.drawText(248, 70, L.wait_rp2040 or "Warte auf Daten vom RP2040...", SMLSIZE + WHITE)
  end
end

function scr.handleInput(event, ts)
  if selCat then
    local handled, gotFocus = selCat:handleInput(6, 47, 226, 26, event, ts, focusRow == 1)
    if gotFocus then focusRow = 1 end
    if handled then return end
  end

  if selParam then
    local handled, gotFocus = selParam:handleInput(6, 93, 226, 28, event, ts, focusRow == 2)
    if gotFocus then focusRow = 2 end
    if handled then return end
  end

  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 6, 142, 226, 28) then
      focusRow = 3
    elseif isTapped(ts, 6, 186, 108, 34) then
      requestSelectedParam()
    elseif isTapped(ts, 124, 186, 108, 34) then
      sendEditedParam()
    end
  end

  if curParam.loaded and editor and editor:handleInput(6, 128, event, ts, focusRow == 3) then
    return
  end

  if event == EVT_ENTER_BREAK then
    if focusRow == 3 then
      sendEditedParam()
      focusRow = 2
    else
      focusRow = (focusRow % 3) + 1
    end
  end
end

return scr
