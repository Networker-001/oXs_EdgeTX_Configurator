-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_params.lua
local ctx = ...
local scr = {}

local catIdx, filtered, selIdx, focusRow = 1, {}, 1, 2
local curParam = {
  loaded = false, id = 0, pType = 0,
  val = 0, editVal = 0, minVal = 0, maxVal = 0, scale = 1, unit = ""
}

function scr.formatScaled(rawVal, scale, unit)
  local txt
  if scale == 1000 then
    txt = string.format("%.3f", rawVal / 1000.0)
  elseif scale == 100 then
    txt = string.format("%.2f", rawVal / 100.0)
  elseif scale == 10 then
    txt = string.format("%.1f", rawVal / 10.0)
  else
    txt = tostring(rawVal)
  end
  if unit and unit ~= "" then
    txt = txt .. " " .. unit
  end
  return txt
end

function scr.formatDisplay(id, rawVal, scale, unit)
  local s = scr.formatScaled(rawVal, scale, unit)
  if id == 32 and rawVal >= 65 and rawVal <= 90 then
    s = s .. " ('" .. string.char(rawVal) .. "')"
  end
  return s
end

local function readInt32(buf, pos)
  local b1, b2, b3, b4 = buf[pos], buf[pos+1], buf[pos+2], buf[pos+3]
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

local function requestSelectedParam()
  local item = filtered[selIdx]
  if not item then return end
  curParam.loaded = false
  curParam.id = item.id
  ctx.sendSubCmd(0x05, { item.id })
end

local function sendEditedParam()
  if not curParam.loaded then return end
  local b1, b2, b3, b4 = writeInt32(curParam.editVal)
  ctx.sendSubCmd(0x07, { curParam.id, b1, b2, b3, b4 })
end

local function applyCategoryFilter()
  local activeCat = ctx.categories[catIdx] or "Alle"
  filtered = {}
  for i = 1, #ctx.params do
    local p = ctx.params[i]
    if activeCat == "Alle" or p.cat == activeCat then
      filtered[#filtered + 1] = p
    end
  end
  selIdx = 1
  requestSelectedParam()
end

function scr.init()
  catIdx = 1
  focusRow = 2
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

    curParam.loaded  = true
    curParam.id      = data[p1]
    curParam.pType   = data[p2]
    curParam.val     = readInt32(data, 7)
    curParam.editVal = curParam.val
    curParam.minVal  = readInt32(data, 11)
    curParam.maxVal  = readInt32(data, 15)
    curParam.scale   = scale
    curParam.unit    = table.concat(uChars)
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
  local activeCat = ctx.categories[catIdx] or "Alle"
  local item = filtered[selIdx]

  lcd.drawText(6, 32, "Kategorie:", SMLSIZE + LIGHTGREY)
  lcd.drawFilledRectangle(6, 47, 226, 26, (focusRow == 1) and BLUE or DARKGREY)
  lcd.drawText(12, 52, "< " .. activeCat .. " >", WHITE + BOLD)

  lcd.drawText(6, 78, string.format("Parameter (%d/%d):", selIdx, #filtered), SMLSIZE + LIGHTGREY)
  lcd.drawFilledRectangle(6, 93, 226, 28, (focusRow == 2) and BLUE or DARKGREY)
  if item then
    lcd.drawText(12, 99, string.format("#%d %s", item.id, item.name), WHITE + BOLD)
  else
    lcd.drawText(12, 99, "Keine Eintraege", RED)
  end

  lcd.drawText(6, 128, "Neuer Wert:", SMLSIZE + LIGHTGREY)
  lcd.drawFilledRectangle(46, 144, 146, 32, (focusRow == 3) and BLUE or DARKGREY)
  if curParam.loaded then
    local valStr = scr.formatDisplay(curParam.id, curParam.editVal, curParam.scale, curParam.unit)
    lcd.drawText(54, 150, valStr, MIDSIZE + YELLOW)
  else
    lcd.drawText(54, 152, "Lade...", WHITE)
  end

  drawButton(6,   144, 36, 32, " - ", DARKGREY)
  drawButton(196, 144, 36, 32, " + ", DARKGREY)
  drawButton(6,   190, 108, 34, "Abrufen", DARKGREY)
  drawButton(124, 190, 108, 34, "Senden", (curParam.loaded and curParam.editVal ~= curParam.val) and GREEN or DARKGREY)

  lcd.drawText(6, 236, "Tipp: Danach im Tab 'Befehle'", SMLSIZE + LIGHTGREY)
  lcd.drawText(6, 250, "'Save Config' ausfuehren!", SMLSIZE + LIGHTGREY)

  lcd.drawRectangle(242, 30, 236, 156, GREY)
  lcd.drawText(248, 34, "Parameter-Details:", SMLSIZE + YELLOW)

  if item and curParam.loaded then
    local curStr = scr.formatDisplay(curParam.id, curParam.val, curParam.scale, curParam.unit)
    lcd.drawText(248, 56,  "ID: " .. item.id .. "  [" .. item.cat .. "]", SMLSIZE + LIGHTGREY)
    lcd.drawText(248, 74,  item.name, BOLD + WHITE)
    lcd.drawText(248, 98,  "Aktuell (RP2040):", SMLSIZE + LIGHTGREY)
    lcd.drawText(248, 114, curStr, MIDSIZE + GREEN)
    lcd.drawText(248, 146, "Min: " .. scr.formatScaled(curParam.minVal, curParam.scale, ""), SMLSIZE + WHITE)
    lcd.drawText(248, 162, "Max: " .. scr.formatScaled(curParam.maxVal, curParam.scale, ""), SMLSIZE + WHITE)
  else
    lcd.drawText(248, 70, "Warte auf Daten vom RP2040...", SMLSIZE + LIGHTGREY)
  end
end

function scr.handleInput(event, ts)
  local step = (curParam.scale >= 1000) and 10 or 1

  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 6, 47, 226, 26) then
      focusRow = 1; catIdx = (catIdx % #ctx.categories) + 1; applyCategoryFilter()
    elseif isTapped(ts, 6, 93, 226, 28) then
      focusRow = 2; if #filtered > 0 then selIdx = (selIdx % #filtered) + 1; requestSelectedParam() end
    elseif isTapped(ts, 46, 144, 146, 32) then
      focusRow = 3
    elseif isTapped(ts, 6, 144, 36, 32) and curParam.loaded then
      curParam.editVal = math.max(curParam.minVal, curParam.editVal - step)
    elseif isTapped(ts, 196, 144, 36, 32) and curParam.loaded then
      curParam.editVal = math.min(curParam.maxVal, curParam.editVal + step)
    elseif isTapped(ts, 6, 190, 108, 34) then
      requestSelectedParam()
    elseif isTapped(ts, 124, 190, 108, 34) then
      sendEditedParam()
    end
  end

  if event == EVT_ENTER_BREAK then
    if focusRow == 3 then sendEditedParam(); focusRow = 2 else focusRow = (focusRow % 3) + 1 end
  elseif event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST or event == EVT_PLUS_REPT then
    if focusRow == 1 then catIdx = (catIdx % #ctx.categories) + 1; applyCategoryFilter()
    elseif focusRow == 2 and #filtered > 0 then selIdx = (selIdx % #filtered) + 1; requestSelectedParam()
    elseif focusRow == 3 and curParam.loaded then curParam.editVal = math.min(curParam.maxVal, curParam.editVal + step) end
  elseif event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST or event == EVT_MINUS_REPT then
    if focusRow == 1 then catIdx = (catIdx - 2) % #ctx.categories + 1; applyCategoryFilter()
    elseif focusRow == 2 and #filtered > 0 then selIdx = (selIdx - 2) % #filtered + 1; requestSelectedParam()
    elseif focusRow == 3 and curParam.loaded then curParam.editVal = math.max(curParam.minVal, curParam.editVal - step) end
  end
end

return scr
