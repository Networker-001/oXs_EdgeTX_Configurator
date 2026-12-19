-- /SCRIPTS/TOOLS/oXsConfig/select_widget.lua
local SelectWidget = {}
SelectWidget.__index = SelectWidget

local SEL_BLUE = lcd.RGB(0, 95, 175)

function SelectWidget.new(opts)
  local self = setmetatable({}, SelectWidget)
  self.items    = opts.items or {}
  self.index    = opts.index or 1
  self.formatFn = opts.formatFn or nil
  self.onChange = opts.onChange or nil
  return self
end

function SelectWidget:setItems(items, newIndex)
  self.items = items or {}
  self.index = newIndex or 1
  if self.index < 1 then self.index = 1 end
  if self.index > #self.items and #self.items > 0 then self.index = #self.items end
end

function SelectWidget:step(dir)
  local cnt = #self.items
  if cnt <= 0 then return end
  self.index = ((self.index - 1 + dir) % cnt) + 1
  if self.onChange then
    self.onChange(self.index, self.items[self.index])
  end
end

function SelectWidget:draw(x, y, w, h, isFocused)
  local btnW = 28
  local midX = x + btnW + 2
  local midW = w - (btnW * 2) - 4
  local yTxt = y + math.floor((h - 16) / 2)

  -- Linker Pfeil-Button [<]
  lcd.drawFilledRectangle(x, y, btnW, h, SEL_BLUE)
  lcd.drawRectangle(x, y, btnW, h, isFocused and YELLOW or WHITE)
  lcd.drawText(x + 10, yTxt, "<", SMLSIZE + WHITE)

  -- Mittleres Anzeigefeld (dunkelgrau = eindeutig Auswahlfeld, kein Aktions-Button)
  lcd.drawFilledRectangle(midX, y, midW, h, DARKGREY)
  lcd.drawRectangle(midX, y, midW, h, isFocused and YELLOW or GREY)

  local cnt = #self.items
  local label = "Keine Eintraege"
  local txtCol = LIGHTGREY
  if cnt > 0 and self.items[self.index] then
    local item = self.items[self.index]
    label = self.formatFn and self.formatFn(item, self.index, cnt) or tostring(item)
    txtCol = isFocused and YELLOW or WHITE
  end
  lcd.drawText(midX + 6, yTxt, label, SMLSIZE + txtCol)

  -- Rechter Pfeil-Button [>]
  local rX = x + w - btnW
  lcd.drawFilledRectangle(rX, y, btnW, h, SEL_BLUE)
  lcd.drawRectangle(rX, y, btnW, h, isFocused and YELLOW or WHITE)
  lcd.drawText(rX + 10, yTxt, ">", SMLSIZE + WHITE)
end

function SelectWidget:handleInput(x, y, w, h, event, ts, isFocused)
  local btnW = 28

  -- Touch auf linken oder rechten Pfeil-Button
  if ts and event == EVT_TOUCH_TAP then
    if ts.y >= y and ts.y <= (y + h) then
      if ts.x >= x and ts.x <= (x + btnW) then
        self:step(-1)
        return true, true -- (handled, gotFocus)
      elseif ts.x >= (x + w - btnW) and ts.x <= (x + w) then
        self:step(1)
        return true, true
      elseif ts.x > (x + btnW) and ts.x < (x + w - btnW) then
        return false, true -- Tipp ins Mittelfeld setzt nur Fokus
      end
    end
  end

  -- Drehrad / Plus / Minus wenn dieses Widget den Fokus hat
  if isFocused then
    if event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST or event == EVT_PLUS_REPT then
      self:step(1)
      return true, true
    elseif event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST or event == EVT_MINUS_REPT then
      self:step(-1)
      return true, true
    end
  end

  return false, false
end

return SelectWidget
