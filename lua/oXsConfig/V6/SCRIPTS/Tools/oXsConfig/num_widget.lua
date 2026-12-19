-- /SCRIPTS/TOOLS/oXsConfig/num_widget.lua
-- Wiederverwendbares Zahlen-Eingabefeld mit Schrittweiten-Pfeilen & EdgeTX-Theme-Farben

local NumEditor = {}
NumEditor.__index = NumEditor

-- EdgeTX Theme-Farben sicher aufloesen (mit Fallback)
local COL_BG_FIELD  = COLOR_THEME_PRIMARY1   or BLACK
local COL_TXT_FIELD = COLOR_THEME_PRIMARY2   or WHITE
local COL_BTN_BG    = COLOR_THEME_SECONDARY1 or DARKGREY
local COL_BTN_TXT   = COLOR_THEME_SECONDARY2 or WHITE
local COL_FOCUS     = COLOR_THEME_FOCUS      or BLUE
local COL_ACCENT    = COLOR_THEME_WARNING    or YELLOW
local COL_LABEL     = COLOR_THEME_PRIMARY1   or BLACK

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

-- Formatiert Rohwert anhand von scale (1, 10, 100, 1000)
function NumEditor.formatRaw(val, scale, unit)
  local txt
  if scale == 1000 then
    txt = string.format("%.3f", val / 1000.0)
  elseif scale == 100 then
    txt = string.format("%.2f", val / 100.0)
  elseif scale == 10 then
    txt = string.format("%.1f", val / 10.0)
  else
    txt = tostring(val)
  end
  if unit and unit ~= "" then
    txt = txt .. " " .. unit
  end
  return txt
end

-- Erzeugt eine neue Editor-Instanz
function NumEditor.new(opts)
  opts = opts or {}
  local self = setmetatable({}, NumEditor)
  self.label       = opts.label or "Wert"
  self.value       = opts.value or 0
  self.min         = opts.min or -2147483648
  self.max         = opts.max or 2147483647
  self.scale       = opts.scale or 1
  self.unit        = opts.unit or ""
  self.isDiscrete  = opts.isDiscrete or false -- true bei Auswahllisten / Pins / Kanaelen
  self.formatFn    = opts.formatFn or nil     -- optionale eigene Anzeige-Funktion(val)
  self.stepFn      = opts.stepFn or nil       -- optionale eigene Schritt-Funktion(dir)
  self.onChange    = opts.onChange or nil
  self.steps       = { 1, 10, 100, 1000 }
  self.stepIdx     = 1
  self:updateStepsForScale()
  return self
end

-- Passt die verfuegbaren Schrittweiten sinnvoll an scale und Wertebereich an
function NumEditor:updateStepsForScale()
  if self.scale == 1000 then
    -- 0.001, 0.010, 0.100, 1.000, 10.000
    self.steps = { 1, 10, 100, 1000, 10000 }
    self.stepIdx = 2 -- Start bei 0.010
  elseif self.scale == 100 then
    -- 0.01, 0.05, 0.10, 0.50, 1.00, 5.00
    self.steps = { 1, 5, 10, 50, 100, 500 }
    self.stepIdx = 2 -- Start bei 0.05
  elseif self.scale == 10 then
    -- 0.1, 1.0, 10.0, 100.0
    self.steps = { 1, 10, 100, 1000 }
    self.stepIdx = 1
  else
    -- Ganzzahlen: 1, 10, 100, 1000 (je nach Max-Wert begrenzt)
    local span = math.abs((self.max or 1000) - (self.min or 0))
    if span >= 10000 then
      self.steps = { 1, 10, 100, 1000 }
    elseif span >= 500 then
      self.steps = { 1, 10, 100 }
    elseif span >= 30 then
      self.steps = { 1, 10 }
    else
      self.steps = { 1 }
    end
    self.stepIdx = 1
  end
end

function NumEditor:configure(cfg)
  if cfg.label ~= nil      then self.label = cfg.label end
  if cfg.value ~= nil      then self.value = cfg.value end
  if cfg.min ~= nil        then self.min = cfg.min end
  if cfg.max ~= nil        then self.max = cfg.max end
  if cfg.scale ~= nil      then self.scale = (cfg.scale == 0) and 1 or cfg.scale end
  if cfg.unit ~= nil       then self.unit = cfg.unit end
  if cfg.isDiscrete ~= nil then self.isDiscrete = cfg.isDiscrete end
  if cfg.formatFn ~= nil   then self.formatFn = cfg.formatFn end
  if cfg.stepFn ~= nil     then self.stepFn = cfg.stepFn end
  self:updateStepsForScale()
end

function NumEditor:changeStep(dir)
  if self.isDiscrete or #self.steps <= 1 then return end
  self.stepIdx = self.stepIdx + dir
  if self.stepIdx < 1 then self.stepIdx = #self.steps end
  if self.stepIdx > #self.steps then self.stepIdx = 1 end
end

function NumEditor:applyDelta(dir)
  if self.stepFn then
    self.value = self.stepFn(dir, self.value)
  else
    local st = self.steps[self.stepIdx] or 1
    local nv = self.value + (dir * st)
    if nv < self.min then nv = self.min end
    if nv > self.max then nv = self.max end
    self.value = nv
  end
  if self.onChange then self.onChange(self.value) end
end

local function drawMiniBtn(x, y, w, h, txt, bg, fg)
  lcd.drawFilledRectangle(x, y, w, h, bg)
  lcd.drawRectangle(x, y, w, h, WHITE)
  lcd.drawText(x + math.floor(w / 2), y + math.floor((h - 30) / 2), txt, SMLSIZE + BOLD + fg + CENTER)
end

-- Zeichnet Label + 5-teilige Leiste (Gesamtbreite 226 px bei x=6)
-- Layout: [ - (28) ] [ < (28) ] [   Wert (106)   ] [ > (28) ] [ + (28) ] + Luecken
function NumEditor:draw(x, y, isFocused, loadingText)
  local showArrows = (not self.isDiscrete) and (#self.steps > 1)

  -- Beschriftung + aktuelle Schrittweite oben drueber
  local header = self.label
  if showArrows then
    local curSt = self.steps[self.stepIdx] or 1
    header = header .. " (x" .. NumEditor.formatRaw(curSt, self.scale, "") .. ")"
  end
  lcd.drawText(x, y, header, SMLSIZE + COL_LABEL)

  local rowY = y + 14
  local h    = 28

  -- Aeusserer Plus-Button links
  drawMiniBtn(x, rowY, 28, h, "+", COL_BTN_BG, COL_BTN_TXT)

  -- Innerer Pfeil links (Schrittweite groesser -> nach links in der Zahl)
  if showArrows then
    drawMiniBtn(x + 30, rowY, 26, h, "<", COL_BTN_BG, COL_ACCENT)
  end

  -- Mittleres Wert-Feld (Standard: Weiss auf Blau | Fokus/Laden: Dunkelgrau)
  local SEL_BLUE = lcd.RGB(0, 95, 175)
  local boxX     = showArrows and (x + 58) or (x + 30)
  local boxW     = showArrows and 110 or 166
  local boxBg    = (loadingText or isFocused) and DARKGREY or SEL_BLUE

  lcd.drawFilledRectangle(boxX, rowY, boxW, h, boxBg)
  lcd.drawRectangle(boxX, rowY, boxW, h, isFocused and YELLOW or GREY)

  local dispTxt
  if loadingText then
    dispTxt = loadingText
    lcd.drawText(boxX + math.floor(boxW / 2), rowY + 6, dispTxt, SMLSIZE + LIGHTGREY + CENTER)
  else
    if self.formatFn then
      dispTxt = self.formatFn(self.value)
    else
      dispTxt = NumEditor.formatRaw(self.value, self.scale, self.unit)
    end
    local fontFlag = (#dispTxt > 9) and 0 or MIDSIZE
    local yAdj     = (#dispTxt > 9) and 4 or 0
    local txtCol   = isFocused and YELLOW or WHITE
    lcd.drawText(boxX + math.floor(boxW / 2), rowY + yAdj, dispTxt, fontFlag + txtCol + CENTER)
  end

  -- Innerer Pfeil rechts (Schrittweite kleiner -> nach rechts in der Zahl)
  if showArrows then
    drawMiniBtn(x + 170, rowY, 26, h, ">", COL_BTN_BG, COL_ACCENT)
  end

  -- Aeusserer Minus-Button rechts
  drawMiniBtn(x + 198, rowY, 28, h, "-", COL_BTN_BG, COL_BTN_TXT)
end


-- Verarbeitet Touch & Drehrad fuer dieses Widget
function NumEditor:handleInput(x, y, event, ts, isFocused)
  local rowY = y + 14
  local h    = 28
  local showArrows = (not self.isDiscrete) and (#self.steps > 1)

if ts and event == EVT_TOUCH_TAP then
  if isTapped(ts, x, rowY, 28, h) then
    self:applyDelta(1)    -- links: '+'
    return true
  elseif showArrows and isTapped(ts, x + 30, rowY, 26, h) then
    self:changeStep(1)    -- '<': nach links zur naechstgroesseren Stelle
    return true
  elseif showArrows and isTapped(ts, x + 170, rowY, 26, h) then
    self:changeStep(-1)   -- '>': nach rechts zur naechstkleineren Stelle
    return true
  elseif isTapped(ts, x + 198, rowY, 28, h) then
    self:applyDelta(-1)   -- rechts: '-'
    return true
  end
end


  if isFocused then
    if event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST or event == EVT_PLUS_REPT then
      self:applyDelta(1)
      return true
    elseif event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST or event == EVT_MINUS_REPT then
      self:applyDelta(-1)
      return true
    end
  end

  return false
end

return NumEditor
