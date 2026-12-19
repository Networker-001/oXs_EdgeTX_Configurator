-- /SCRIPTS/TOOLS/oXsConfig/screens/scr_cal_mix.lua
local ctx = ...
local scr = {}

local L = (ctx.lang and ctx.lang.mix) or {}

local DARK_GREEN = lcd.RGB(0, 115, 45)

local focusRow   = 1 -- 1 = Auto-Learn senden, 2 = Mischer neu lesen
local previewIdx = 1 -- Index in activeChannels
local showHelp   = false

local activeChannels = {}

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function writeInt16BE(tbl, val)
  if val < 0 then val = val + 65536 end
  tbl[#tbl + 1] = math.floor(val / 256) % 256
  tbl[#tbl + 1] = val % 256
end

local function analyzeEdgeTxMixers()
  activeChannels = {}

  local ailInfo = getFieldInfo("ail")
  local eleInfo = getFieldInfo("ele")
  local rudInfo = getFieldInfo("rud")
  local stickIds = {
    ail = ailInfo and ailInfo.id or nil,
    ele = eleInfo and eleInfo.id or nil,
    rud = rudInfo and rudInfo.id or nil
  }

  local inputMap = {}
  if stickIds.ail then inputMap[stickIds.ail] = { axis = "ail", weight = 100 } end
  if stickIds.ele then inputMap[stickIds.ele] = { axis = "ele", weight = 100 } end
  if stickIds.rud then inputMap[stickIds.rud] = { axis = "rud", weight = 100 } end

  if model and model.getInput then
    for idx = 0, 31 do
      local inp = model.getInput(idx, 0)
      if inp and inp.source then
        local inField = getFieldInfo("input" .. tostring(idx + 1))
        local w = inp.weight or 100
        if inField then
          if stickIds.ail and inp.source == stickIds.ail then
            inputMap[inField.id] = { axis = "ail", weight = w }
          elseif stickIds.ele and inp.source == stickIds.ele then
            inputMap[inField.id] = { axis = "ele", weight = w }
          elseif stickIds.rud and inp.source == stickIds.rud then
            inputMap[inField.id] = { axis = "rud", weight = w }
          end
        end
      end
    end
  end

  if not model or not model.getMixesCount or not model.getMix then return end

  for ch = 0, 15 do
    local mixCount = model.getMixesCount(ch)
    if mixCount > 0 then
      local pctPos = { ail = 0, ele = 0, rud = 0 }
      local pctNeg = { ail = 0, ele = 0, rud = 0 }

      for line = 0, mixCount - 1 do
        local mix = model.getMix(ch, line)
        if mix and mix.source and inputMap[mix.source] then
          local info = inputMap[mix.source]
          local effW = ((mix.weight or 100) * info.weight) / 100.0
          local diff = mix.diff or 0
          local wPos = effW
          local wNeg = -effW
          if diff > 0 then
            wNeg = wNeg * (1.0 - (diff / 100.0))
          elseif diff < 0 then
            wPos = wPos * (1.0 + (diff / 100.0))
          end

          if (mix.multiplex or 0) == 2 then
            pctPos[info.axis] = wPos
            pctNeg[info.axis] = wNeg
          else
            pctPos[info.axis] = pctPos[info.axis] + wPos
            pctNeg[info.axis] = pctNeg[info.axis] + wNeg
          end
        end
      end

      if pctPos.ail ~= 0 or pctPos.ele ~= 0 or pctPos.rud ~= 0 then
        local neutralUs = 1500
        local minUs     = 988
        local maxUs     = 2012
        local rev       = 1

        if model.getOutput then
          local out = model.getOutput(ch)
          if out then
            local ppmC = out.ppmCenter or 0
            local subT = math.floor(((out.offset or 0) * 512) / 1000)
            neutralUs  = 1500 + ppmC + subT
            minUs = 1500 + ppmC + math.floor(((out.min or -1000) * 512) / 1000)
            maxUs = 1500 + ppmC + math.floor(((out.max or 1000) * 512) / 1000)
            if (out.revert or 0) ~= 0 then rev = -1 end
          end
        end

        local function calcDeltaUs(pct)
          local raw = math.floor((pct * rev * 512) / 100.0 + 0.5)
          local target = clamp(neutralUs + raw, minUs, maxUs)
          return target - neutralUs
        end

        activeChannels[#activeChannels + 1] = {
          ch       = ch + 1,
          neutral  = neutralUs,
          minUs    = minUs,
          maxUs    = maxUs,
          rRight   = calcDeltaUs(pctPos.ail),
          rLeft    = calcDeltaUs(pctNeg.ail),
          pUp      = calcDeltaUs(pctPos.ele),
          pDown    = calcDeltaUs(pctNeg.ele),
          yRight   = calcDeltaUs(pctPos.rud),
          yLeft    = calcDeltaUs(pctNeg.rud),
          tagAil   = (pctPos.ail ~= 0) and string.format("Q:%+d%%", math.floor(pctPos.ail * rev + 0.5)) or "",
          tagEle   = (pctPos.ele ~= 0) and string.format("H:%+d%%", math.floor(pctPos.ele * rev + 0.5)) or "",
          tagRud   = (pctPos.rud ~= 0) and string.format("S:%+d%%", math.floor(pctPos.rud * rev + 0.5)) or ""
        }
      end
    end
  end

  if previewIdx > #activeChannels then previewIdx = 1 end
end

local function sendAutoLearnToOxs()
  analyzeEdgeTxMixers()
  if #activeChannels == 0 then
    ctx.addLog(L.log_no_mix or "ERR: Keine Ruder-Mischer!")
    return
  end

  ctx.sendSubCmd(0x08, { 0x20 })

  for i = 1, #activeChannels do
    local c = activeChannels[i]
    local args = { 0x21, c.ch }
    writeInt16BE(args, c.neutral)
    writeInt16BE(args, c.minUs)
    writeInt16BE(args, c.maxUs)
    writeInt16BE(args, c.rRight)
    writeInt16BE(args, c.rLeft)
    writeInt16BE(args, c.pUp)
    writeInt16BE(args, c.pDown)
    writeInt16BE(args, c.yRight)
    writeInt16BE(args, c.yLeft)
    ctx.sendSubCmd(0x08, args)
  end

  ctx.sendSubCmd(0x08, { 0x22 })
  ctx.addLog(string.format(L.log_sent_fmt or "Auto-Learn (%d CH) gesendet!", #activeChannels))
end

function scr.init()
  L = (ctx.lang and ctx.lang.mix) or L
  focusRow = 1
  previewIdx = 1
  showHelp = false
  analyzeEdgeTxMixers()
end

function scr.onMessage(subCmd, data)
end

local function drawButton(x, y, w, h, label, bgColor, isFocused)
  lcd.drawFilledRectangle(x, y, w, h, bgColor)
  lcd.drawRectangle(x, y, w, h, isFocused and (COLOR_THEME_WARNING or YELLOW) or WHITE)
  lcd.drawText(x + 8, y + 6, label, SMLSIZE + WHITE)
end

local function isTapped(ts, x, y, w, h)
  return ts and ts.x >= x and ts.x <= (x + w) and ts.y >= y and ts.y <= (y + h)
end

local function drawHelpBox()
  lcd.drawText(246, 52,  L.help_title or "Knueppelloses Auto-Learn:",  SMLSIZE + (COLOR_THEME_WARNING or YELLOW))
  lcd.drawText(246, 68,  L.help_1     or "Liest Input-Weight, Mischer", SMLSIZE + WHITE)
  lcd.drawText(246, 84,  L.help_2     or "(Diff/V-Leitwerk/Delta) und", SMLSIZE + WHITE)
  lcd.drawText(246, 100, L.help_3     or "Output-Min/Max aus EdgeTX",   SMLSIZE + WHITE)
  lcd.drawText(246, 116, L.help_4     or "und berechnet die exakten",   SMLSIZE + WHITE)
  lcd.drawText(246, 132, L.help_5     or "us-Werte ohne Knueppeln!",    SMLSIZE + DARK_GREEN)
end

local function buildGroupedSlots()
  local qList, hList, sList = {}, {}, {}
  for i = 1, #activeChannels do
    local c = activeChannels[i]
    if c.tagAil ~= "" and #qList < 6 then qList[#qList + 1] = i end
    if c.tagEle ~= "" and #hList < 2 then hList[#hList + 1] = i end
    if c.tagRud ~= "" and #sList < 2 then sList[#sList + 1] = i end
  end

  local slots = {}
  -- Zeile 1..3: 2x3 Querruder (links Q1..Q3, rechts Q4..Q6)
  for idx = 1, 6 do
    local col = (idx <= 3) and 0 or 1
    local row = (idx - 1) % 3
    slots[#slots + 1] = {
      label = "Q" .. tostring(idx),
      chIdx = qList[idx],
      x     = 6 + col * 115,
      y     = 44 + row * 20
    }
  end
  -- Zeile 4: 2 Hoehenruder (H1, H2)
  for idx = 1, 2 do
    slots[#slots + 1] = {
      label = "H" .. tostring(idx),
      chIdx = hList[idx],
      x     = 6 + (idx - 1) * 115,
      y     = 44 + 3 * 20 + 2
    }
  end
  -- Zeile 5: 2 Seitenruder (S1, S2)
  for idx = 1, 2 do
    slots[#slots + 1] = {
      label = "S" .. tostring(idx),
      chIdx = sList[idx],
      x     = 6 + (idx - 1) * 115,
      y     = 44 + 4 * 20 + 4
    }
  end
  return slots
end

function scr.draw()
  local cnt   = #activeChannels
  local slots = buildGroupedSlots()

  lcd.drawText(6, 29, string.format(L.title_slots or "Ruder-Zuordnung (%d Kanaele):", cnt), SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))

  for _, sl in ipairs(slots) do
    local c     = sl.chIdx and activeChannels[sl.chIdx] or nil
    local isSel = (c ~= nil and sl.chIdx == previewIdx)
    local bg    = isSel and (COLOR_THEME_FOCUS or BLUE) or (c and (COLOR_THEME_SECONDARY1 or DARKGREY) or lcd.RGB(45, 45, 45))

    lcd.drawFilledRectangle(sl.x, sl.y, 111, 18, bg)
    if isSel then lcd.drawRectangle(sl.x, sl.y, 111, 18, YELLOW) end

    if c then
      local firstChar = string.sub(sl.label, 1, 1)
      local pctTxt = (firstChar == "Q" and string.sub(c.tagAil, 3))
                  or (firstChar == "H" and string.sub(c.tagEle, 3))
                  or string.sub(c.tagRud, 3)
      lcd.drawText(sl.x + 3, sl.y + 1, string.format("%s:CH%d %s", sl.label, c.ch, pctTxt), SMLSIZE + WHITE)
    else
      lcd.drawText(sl.x + 3, sl.y + 1, sl.label .. ": ---", SMLSIZE + LIGHTGREY)
    end
  end

  -- 1. Schritt: Mischer frisch aus EdgeTX einlesen
  drawButton(6, 154, 226, 26, L.btn_read or "1. EdgeTX auslesen", BLUE, focusRow == 1)

  -- 2. Schritt: An RP2040 senden & dauerhaft im Flash speichern
  drawButton(6, 186, 226, 28, L.btn_send or "2. Senden & Flash speichern", DARK_GREEN, focusRow == 2)

  lcd.drawText(6, 222, L.note_1 or "Beruecksichtigt Input, Mixer", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))
  lcd.drawText(6, 236, L.note_2 or "und Servo-Min/Max/Reverse!", SMLSIZE + (COLOR_THEME_PRIMARY1 or BLACK))

  -- Rechte Seite oben: Detail-Vorschau des gewaehlten Kanals + [?] Hilfe
  lcd.drawRectangle(242, 30, 236, 156, GREY)
  lcd.drawText(248, 34, L.detail_title or "Kanal-Details (us-Hub):", SMLSIZE + (COLOR_THEME_WARNING or YELLOW))

  lcd.drawFilledRectangle(448, 32, 26, 18, showHelp and (COLOR_THEME_FOCUS or BLUE) or (COLOR_THEME_SECONDARY1 or DARKGREY))
  lcd.drawRectangle(448, 32, 26, 18, WHITE)
  lcd.drawText(455, 32, showHelp and "X" or "?", SMLSIZE + WHITE)

  if showHelp then
    drawHelpBox()
  elseif cnt > 0 and activeChannels[previewIdx] then
    local c = activeChannels[previewIdx]
    lcd.drawText(248, 54,  string.format(L.detail_ch_fmt or "CH%d: Mitte %d (%d..%d)", c.ch, c.neutral, c.minUs, c.maxUs), SMLSIZE + DARK_GREEN)
    lcd.drawText(248, 74,  string.format("Roll  R/L: %+d / %+d us", c.rRight, c.rLeft), SMLSIZE + WHITE)
    lcd.drawText(248, 92,  string.format("Pitch U/D: %+d / %+d us", c.pUp, c.pDown), SMLSIZE + WHITE)
    lcd.drawText(248, 110, string.format("Yaw   R/L: %+d / %+d us", c.yRight, c.yLeft), SMLSIZE + WHITE)
    lcd.drawText(248, 136, L.detail_hint1 or "Tippe auf Q/H/S fuer Details", SMLSIZE + LIGHTGREY)
    lcd.drawText(248, 154, L.detail_hint2 or "Tippe auf [?] fuer Anleitung", SMLSIZE + LIGHTGREY)
  else
    lcd.drawText(248, 70, L.no_channels or "Keine Ruder-Kanaele gefunden.", SMLSIZE + WHITE)
  end
end

function scr.handleInput(event, ts)
  if ts and event == EVT_TOUCH_TAP then
    if isTapped(ts, 444, 30, 32, 24) then
      showHelp = not showHelp
    elseif isTapped(ts, 6, 154, 226, 26) then
      focusRow = 1
      analyzeEdgeTxMixers()
      ctx.addLog(L.log_read_ok or "EdgeTX Mischer eingelesen")
    elseif isTapped(ts, 6, 186, 226, 28) then
      focusRow = 2
      sendAutoLearnToOxs()
    else
      local slots = buildGroupedSlots()
      for _, sl in ipairs(slots) do
        if sl.chIdx and isTapped(ts, sl.x, sl.y, 111, 18) then
          previewIdx = sl.chIdx
          break
        end
      end
    end
  end

  if event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST or event == EVT_ROT_LEFT or event == EVT_MINUS_FIRST then
    local order = {}
    local slots = buildGroupedSlots()
    for _, sl in ipairs(slots) do
      if sl.chIdx then
        order[#order + 1] = sl.chIdx
      end
    end
    if #order > 0 then
      local curPos = 1
      for i = 1, #order do
        if order[i] == previewIdx then
          curPos = i
          break
        end
      end
      if event == EVT_ROT_RIGHT or event == EVT_PLUS_FIRST then
        curPos = (curPos % #order) + 1
      else
        curPos = (curPos - 2) % #order + 1
      end
      previewIdx = order[curPos]
    end
  elseif event == EVT_ENTER_BREAK then
    if focusRow == 1 then
      sendAutoLearnToOxs()
    else
      analyzeEdgeTxMixers()
    end
  end
end

return scr
