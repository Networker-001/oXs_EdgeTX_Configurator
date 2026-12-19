-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_commands.lua
local ctx = ...
local scr = {}

local L = (ctx.lang and ctx.lang.commands) or {}

local DARK_GREEN = lcd.RGB(0, 115, 45)

local commands = {
  {
    id = 0x01,
    title = L.save_title or "Save Config (Flash)",
    color = DARK_GREEN,
    confirm = false,
    desc = L.save_desc or {
      "Speichert alle geaenderten",
      "Parameter dauerhaft im Flash",
      "des RP2040.",
      "Kein Neustart erforderlich."
    }
  },
  {
    id = 0x02,
    title = L.reboot_title or "Save & Reboot",
    color = BLUE,
    confirm = false,
    desc = L.reboot_desc or {
      "Speichert die Konfiguration",
      "im Flash und startet den",
      "RP2040 sofort neu.",
      "Wichtig bei Pin-/PID-Aenderung!"
    }
  },
  {
    id = 0x04,
    title = L.drop_title or "Drop & Reboot",
    color = ORANGE,
    confirm = false,
    desc = L.drop_desc or {
      "Startet den RP2040 sofort",
      "neu, OHNE zu speichern.",
      "Verwirft ungespeicherte",
      "Test-Aenderungen im RAM."
    }
  },
  {
    id = 0x03,
    title = L.reset_title or "Flash loeschen",
    color = RED,
    confirm = true,
    desc = L.reset_desc or {
      "ACHTUNG: Setzt ALLE Werte",
      "auf Werkseinstellungen",
      "zurueck und startet den",
      "RP2040 neu!"
    }
  },
  {
    id = 0xFE,
    title = L.exit_title or "Beenden (Exit)",
    color = DARKGREY,
    confirm = false,
    desc = L.exit_desc or {
      "Beendet oXsConfig und kehrt",
      "zurueck zum EdgeTX-Menue.",
      "Vorher Save Config nicht",
      "vergessen!"
    }
  }
}

local selIdx = 1
local confirmArmed = false

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

local function selectCommand(newIdx)
  selIdx = newIdx
  confirmArmed = false
end

local function executeSelected()
  local cmd = commands[selIdx]
  if not cmd then return end

  if cmd.confirm and not confirmArmed then
    confirmArmed = true
    ctx.addLog(L.log_warn or "WARNUNG: Nochmal druecken!")
    if ctx and ctx.feedback then ctx.feedback("err") end
    return
  end

  confirmArmed = false

  if cmd.id == 0xFE then
    ctx.requestExit = true
    return
  end

  ctx.addLog((L.log_send_prefix or "Sende: ") .. cmd.title)
  ctx.sendSubCmd(0x08, { cmd.id })
end

function scr.init()
  L = (ctx.lang and ctx.lang.commands) or L
  selIdx = 1
  confirmArmed = false
end

function scr.onMessage(subCmd, data)
end

function scr.draw()
  lcd.drawText(6, 30, L.title_sec or "System-Befehle:", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))

  for i = 1, #commands do
    local y = 46 + (i - 1) * 34
    local cmd = commands[i]
    local isSel = (i == selIdx)
    lcd.drawFilledRectangle(6, y, 226, 28, isSel and cmd.color or (COLOR_THEME_SECONDARY1 or DARKGREY))
    if isSel then lcd.drawRectangle(6, y, 226, 28, YELLOW) end
    lcd.drawText(12, y + 3, cmd.title, SMLSIZE + WHITE)
  end

  local btnCol = confirmArmed and RED or DARK_GREEN
  local btnTxt = confirmArmed and (L.btn_confirm_del or "WIRKLICH LOESCHEN?") or (L.btn_exec or "Befehl ausfuehren")
  lcd.drawFilledRectangle(6, 224, 226, 34, btnCol)
  lcd.drawRectangle(6, 224, 226, 34, WHITE)
  lcd.drawText(26, 232, btnTxt, WHITE + BOLD)

  -- Rechte Seite oben: Befehls-Info + Liste ungespeicherter Aenderungen
  lcd.drawRectangle(242, 30, 236, 156, GREY)
  local dirtyCnt = (ctx and ctx.dirtyList) and #ctx.dirtyList or 0

  local cur = commands[selIdx]
  if cur then
    lcd.drawText(248, 34, cur.title, BOLD + (COLOR_THEME_WARNING or YELLOW))
    local maxDesc = (dirtyCnt > 0) and math.min(#cur.desc, 2) or math.min(#cur.desc, 3)
    for lineIdx = 1, maxDesc do
      lcd.drawText(248, 36 + (lineIdx * 15), cur.desc[lineIdx], SMLSIZE + WHITE)
    end
  end

  -- Trennlinie & Live-Liste der ungespeicherten Aenderungen
  local listTop = 102
  lcd.drawLine(246, listTop, 474, listTop, SOLID, GREY)
  lcd.drawText(248, listTop + 3, string.format(L.unsaved_fmt or "Ungespeichert (%d):", dirtyCnt), SMLSIZE + (dirtyCnt > 0 and ORANGE or DARK_GREEN))

  if dirtyCnt == 0 then
    lcd.drawText(248, listTop + 19, L.all_saved or "Alles im Flash gespeichert.", SMLSIZE + LIGHTGREY)
  else
    local maxShow = math.min(dirtyCnt, 3)
    for i = 1, maxShow do
      local entry = ctx.dirtyList[i]
      local line = "- " .. entry.text
      if #line > 32 then line = string.sub(line, 1, 32) end
      lcd.drawText(248, listTop + 3 + (i * 15), line, SMLSIZE + WHITE)
    end
    if dirtyCnt > 3 then
      lcd.drawText(248, listTop + 63, string.format(L.more_fmt or "... +%d weitere Aenderungen", dirtyCnt - 3), SMLSIZE + YELLOW)
    end
  end
end

function scr.handleInput(event, ts)
  if ts and event == EVT_TOUCH_TAP then
    for i = 1, #commands do
      local y = 46 + (i - 1) * 34
      if isTapped(ts, 6, y, 226, 28) then
        selectCommand(i)
      end
    end
    if isTapped(ts, 6, 224, 226, 34) then
      executeSelected()
    end
  end

  if event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST then
    selectCommand((selIdx % #commands) + 1)
  elseif event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST then
    selectCommand((selIdx - 2) % #commands + 1)
  elseif event == EVT_ENTER_BREAK then
    executeSelected()
  end
end

return scr
