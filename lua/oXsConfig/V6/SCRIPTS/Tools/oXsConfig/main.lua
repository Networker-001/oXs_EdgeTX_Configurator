-- /SCRIPTS/TOOLS/oXsConfig/main.lua
local BASE_PATH = "/SCRIPTS/TOOLS/oXsConfig/"

local OXS_ADDR   = 0xC8
local RADIO_ADDR = 0xEA
local APP_ID     = 0x4F

local SUB = {
  GET_VAL    = 0x05,
  VAL_REPLY  = 0x06,
  SET_VAL    = 0x07,
  EXEC_CMD   = 0x08,
  STATUS_MSG = 0x09
}

local LANGUAGE = "de" -- Umschalter: "de" oder "en"
local langChunk = loadScript(BASE_PATH .. "lang_" .. LANGUAGE .. ".lua")
local loadedLang = langChunk and langChunk() or {}
local L = loadedLang.main or {}

local ctx = {
  requestExit = false,
  lang        = loadedLang,
  params      = {},
  categories  = { L.cat_all or "Alle" },
  logs        = { L.log_ready or "oXsConfig bereit." },
  dirtyList   = {},
  sendSubCmd  = nil,
  addLog      = nil,
  feedback    = nil
}

function ctx.addLog(msg)
  msg = tostring(msg)
  while #msg > 0 do
    local line = string.sub(msg, 1, 32)
    msg = string.sub(msg, 33)
    table.insert(ctx.logs, 1, line)
    if #ctx.logs > 4 then
      table.remove(ctx.logs)
    end
  end
end

local lastFbTime = 0

function ctx.feedback(kind)
  local now = getTime()
  if (now - lastFbTime) < 30 then return end -- Sperre: max. 1x alle 300 ms
  lastFbTime = now

  if kind == "send" then
    if playHaptic then playHaptic(10, 0, PLAY_NOW) end
    if playTone then playTone(1200, 20, 0, PLAY_NOW) end
  elseif kind == "ok" then
    if playHaptic then playHaptic(15, 0, PLAY_NOW) end
    if playTone then playTone(1600, 30, 0, PLAY_NOW) end
  elseif kind == "err" then
    if playHaptic then playHaptic(40, 0, PLAY_NOW) end
    if playTone then playTone(400, 90, 0, PLAY_NOW) end
  end
end

local function recordDirtyChange(subCmd, extraBytes)
  if not extraBytes or #extraBytes == 0 then return end
  local idx1 = 1
  if subCmd == SUB.SET_VAL and #extraBytes >= 5 then
    local pId = extraBytes[idx1]
    local val = ((extraBytes[2] * 256 + extraBytes[3]) * 256 + extraBytes[4]) * 256 + extraBytes[5]
    if val >= 2147483648 then val = val - 4294967296 end
    local pName = "Param #" .. tostring(pId)
    for i = 1, #ctx.params do
      if ctx.params[i].id == pId then
        pName = string.format("#%d %s", pId, ctx.params[i].name)
        break
      end
    end
    for i = 1, #ctx.dirtyList do
      if ctx.dirtyList[i].key == ("P" .. tostring(pId)) then
        ctx.dirtyList[i].text = string.format("%s = %d", pName, val)
        return
      end
    end
    ctx.dirtyList[#ctx.dirtyList + 1] = { key = "P" .. tostring(pId), text = string.format("%s = %d", pName, val) }
  elseif subCmd == SUB.EXEC_CMD then
    local cmd = extraBytes[idx1]
    if cmd == 0x01 then
      return
    elseif cmd >= 0x02 and cmd <= 0x0F then
      ctx.dirtyList = {}
      return
    end

    local defaultCmdNames = {
      [0x10] = "Gyro Horizontal-Cal",
      [0x11] = "Gyro 6-Lagen Messung",
      [0x12] = "Gyro 6-Lagen Abschluss",
      [0x13] = "Gyro Vertikal-Cal",
      [0x14] = "Gyro Nullpunkt",
      [0x20] = "Volt/Curr Auto-Abgleich",
      [0x30] = "Stabi Mix Auto-Learn"
    }
    local cmdNames = L.cmd_names or defaultCmdNames
    local label = cmdNames[cmd] or defaultCmdNames[cmd] or string.format(L.cmd_cal_fmt or "Kalibrierung (0x%02X)", cmd)
    for i = 1, #ctx.dirtyList do
      if ctx.dirtyList[i].key == ("C" .. tostring(cmd)) then return end
    end
    ctx.dirtyList[#ctx.dirtyList + 1] = { key = "C" .. tostring(cmd), text = label }
  end
end

local spTxQueue = {}
local lastSpTxTime = 0

local function processSportTxQueue()
  if #spTxQueue == 0 or not sportTelemetryPush then return end
  if (getTime() - lastSpTxTime) < 4 then return end
  local item = spTxQueue[1]
  if sportTelemetryPush(item[1], item[2], item[3], item[4]) then
    table.remove(spTxQueue, 1)
    lastSpTxTime = getTime()
  end
end

local function toSigned32(u)
  if u >= 2147483648 then return u - 4294967296 end
  return u
end

local function toSigned32(u)
  if u >= 2147483648 then return u - 4294967296 end
  return u
end

function ctx.sendSubCmd(subCmd, extraBytes)
  local payload = { OXS_ADDR, RADIO_ADDR, APP_ID, subCmd }
  if extraBytes then
    for i = 1, #extraBytes do
      payload[#payload + 1] = extraBytes[i]
    end
  end
  if subCmd == SUB.SET_VAL or subCmd == SUB.EXEC_CMD then
    recordDirtyChange(subCmd, extraBytes)
    ctx.feedback("send")
  end

  local crsfOk = false
  if crossfireTelemetryPush then
    crsfOk = crossfireTelemetryPush(0x32, payload)
  end

  local sportOk = false
  if (not crsfOk) and sportTelemetryPush then
    if subCmd == 0x05 then
      for i = #spTxQueue, 1, -1 do
        local w = spTxQueue[i][4]
        if w < 0 then w = w + 4294967296 end
        local cmdByte = math.floor(w / 65536) % 256
        if cmdByte == 0x05 then
          table.remove(spTxQueue, i)
        end
      end
    end

    local body = { subCmd }
    if extraBytes then
      for i = 1, #extraBytes do
        body[#body + 1] = extraBytes[i]
      end
    end
    local bodyLen = #body
    local i1, i2 = 1, 2
    local b1 = body[i1] or 0
    local b2 = body[i2] or 0
    local w0 = toSigned32(0x00 + (bodyLen * 256) + (b1 * 65536) + (b2 * 16777216))
    spTxQueue[#spTxQueue + 1] = { 0x0D, 0x31, 0x52F0, w0 }

    local pos = 3
    local pktIdx = 1
    while pos <= bodyLen do
      local c1 = body[pos] or 0; pos = pos + 1
      local c2 = body[pos] or 0; pos = pos + 1
      local c3 = body[pos] or 0; pos = pos + 1
      local w = toSigned32(pktIdx + (c1 * 256) + (c2 * 65536) + (c3 * 16777216))
      spTxQueue[#spTxQueue + 1] = { 0x0D, 0x31, 0x52F0, w }
      pktIdx = pktIdx + 1
    end
    processSportTxQueue()
    sportOk = true
  end

  return crsfOk or sportOk
end


local function buildCategories()
  local allName = L.cat_all or "Alle"
  local seen = { [allName] = true }
  ctx.categories = { allName }
  for i = 1, #ctx.params do
    local c = ctx.params[i].cat
    if c and not seen[c] then
      seen[c] = true
      ctx.categories[#ctx.categories + 1] = c
    end
  end
end

local tabTitles = L.tabs or { "Pins", "Param", "Volt", "Gyro", "Stabi", "Mix", "Befehle" }
local tabs = {
  { title = tabTitles[1] or "Pins",    file = "scr_pins.lua" },
  { title = tabTitles[2] or "Param",   file = "scr_params.lua" },
  { title = tabTitles[3] or "Volt",    file = "scr_cal_volt.lua" },
  { title = tabTitles[4] or "Gyro",    file = "scr_cal_gyro.lua" },
  { title = tabTitles[5] or "Stabi",   file = "scr_cal_stabi.lua" },
  { title = tabTitles[6] or "Mix",     file = "scr_cal_mix.lua" },
  { title = tabTitles[7] or "Befehle", file = "scr_commands.lua" }
}

local currentTab = 1
local activeScreen = nil

local function switchTab(idx)
  if idx < 1 then idx = #tabs end
  if idx > #tabs then idx = 1 end
  currentTab = idx
  activeScreen = nil
  collectgarbage("collect")
  local chunk, err = loadScript(BASE_PATH .. "screens/" .. tabs[idx].file)

  if chunk then
    activeScreen = chunk(ctx)
    if activeScreen and activeScreen.init then
      activeScreen.init()
    end
  else
    ctx.addLog("SCR: " .. tostring(err))
  end
end

local function readZString(buf, startIdx)
  local chars = {}
  local i = startIdx
  while i <= #buf and buf[i] ~= 0 do
    chars[#chars + 1] = string.char(buf[i])
    i = i + 1
  end
  return table.concat(chars), i + 1
end

local function pollCrsf()
  local cmd, data = crossfireTelemetryPop()
  if cmd ~= 0x32 or not data or #data < 4 then return end
  local i1, i2, i3, i4, i5 = 1, 2, 3, 4, 5
  if data[i1] ~= RADIO_ADDR or data[i2] ~= OXS_ADDR or data[i3] ~= APP_ID then return end

  local subCmd = data[i4]

  if subCmd == SUB.STATUS_MSG and #data >= 6 then
    local statusCode = data[i5]
    local msgText, _ = readZString(data, 6)
    local prefix = (statusCode == 0) and "OK: " or "ERR: "
    ctx.addLog(prefix .. msgText)
    if ctx.feedback then
      ctx.feedback((statusCode == 0) and "ok" or "err")
    end
    if statusCode == 0 then
      local lowMsg = string.lower(msgText)
      if string.find(lowMsg, "save") or string.find(lowMsg, "drop") or
         string.find(lowMsg, "reboot") or string.find(lowMsg, "reset") or
         string.find(lowMsg, "reload") then
        ctx.dirtyList = {}
      end
    end
    if activeScreen and activeScreen.onMessage then
      activeScreen.onMessage(subCmd, data)
    end
  else
    if activeScreen and activeScreen.onMessage then
      activeScreen.onMessage(subCmd, data)
    end
  end
end

local spRxBody = {}
local spExpectedLen = 0
local spNextIdx = 0

local function pollSport_o()
  if not sportTelemetryPop then return end
  local sensorId, frameId, dataId, value = sportTelemetryPop()
  if not sensorId or dataId ~= 0x52F0 or frameId ~= 0x32 then return end

  local b0 = value % 256
  local b1 = math.floor(value / 256) % 256
  local b2 = math.floor(value / 65536) % 256
  local b3 = math.floor(value / 16777216) % 256

  if b0 == 0x00 then
    spExpectedLen = b1
    spRxBody = {}
    if spExpectedLen >= 1 then spRxBody[1] = b2 end
    if spExpectedLen >= 2 then spRxBody[2] = b3 end
    spNextIdx = 1
  elseif spExpectedLen > 0 and b0 == spNextIdx then
    spNextIdx = spNextIdx + 1
    if #spRxBody < spExpectedLen then spRxBody[#spRxBody + 1] = b1 end
    if #spRxBody < spExpectedLen then spRxBody[#spRxBody + 1] = b2 end
    if #spRxBody < spExpectedLen then spRxBody[#spRxBody + 1] = b3 end
  else
    spExpectedLen = 0
    return
  end

  if spExpectedLen > 0 and #spRxBody >= spExpectedLen then
    spExpectedLen = 0
    local subCmd = spRxBody[1]
    local fakeData = { RADIO_ADDR, OXS_ADDR, APP_ID }
    for i = 1, #spRxBody do
      fakeData[3 + i] = spRxBody[i]
    end
    if subCmd == SUB.STATUS_MSG and #fakeData >= 6 then
      local i5 = 5
      local statusCode = fakeData[i5]
      local msgText, _ = readZString(fakeData, 6)
      local prefix = (statusCode == 0) and "OK: " or "ERR: "
      ctx.addLog(prefix .. msgText)
      if ctx.feedback then ctx.feedback((statusCode == 0) and "ok" or "err") end
    end
    if activeScreen and activeScreen.onMessage then
      activeScreen.onMessage(subCmd, fakeData)
    end
  end
end

local spDbgDone = false

local function pollSport()
  if not sportTelemetryPop then return end
  for _ = 1, 16 do
    local sensorId, frameId, dataId, value = sportTelemetryPop()
    if not sensorId then break end
    if sensorId < 0 then sensorId = sensorId + 256 end
    if frameId < 0 then frameId = frameId + 256 end
    if dataId < 0 then dataId = dataId + 65536 end
    if value < 0 then value = value + 4294967296 end

    local b0, b1, b2, b3 = nil, nil, nil, nil

    if dataId == 0x52F0 and (frameId == 0x32 or frameId == 0x10) then
      b0 = value % 256
      b1 = math.floor(value / 256) % 256
      b2 = math.floor(value / 65536) % 256
      b3 = math.floor(value / 16777216) % 256
    elseif sensorId == 0xF0 and frameId == 0x52 then
      b0 = dataId % 256
      b1 = math.floor(dataId / 256) % 256
      b2 = value % 256
      b3 = math.floor(value / 256) % 256
    end

    if b0 ~= nil then
      if b0 == 0x00 then
        spExpectedLen = b1
        spRxBody = {}
        if spExpectedLen >= 1 then spRxBody[1] = b2 end
        if spExpectedLen >= 2 then spRxBody[2] = b3 end
        spNextIdx = 1
      elseif spExpectedLen > 0 and b0 == spNextIdx then
        spNextIdx = spNextIdx + 1
        if #spRxBody < spExpectedLen then spRxBody[#spRxBody + 1] = b1 end
        if #spRxBody < spExpectedLen then spRxBody[#spRxBody + 1] = b2 end
        if #spRxBody < spExpectedLen then spRxBody[#spRxBody + 1] = b3 end
      else
        spExpectedLen = 0
      end

      if spExpectedLen > 0 and #spRxBody >= spExpectedLen then
        spExpectedLen = 0
        local subCmd = spRxBody[1]
        local fakeData = { RADIO_ADDR, OXS_ADDR, APP_ID }
        for i = 1, #spRxBody do
          fakeData[3 + i] = spRxBody[i]
        end
        if subCmd == SUB.STATUS_MSG and #fakeData >= 6 then
          local statusCode = fakeData[5]
          local msgText, _ = readZString(fakeData, 6)
          local prefix = (statusCode == 0) and "OK: " or "ERR: "
          ctx.addLog(prefix .. msgText)
          if ctx.feedback then ctx.feedback((statusCode == 0) and "ok" or "err") end
        end
        if activeScreen and activeScreen.onMessage then
          activeScreen.onMessage(subCmd, fakeData)
        end
      end
    end
  end
end





local function drawShell()
  lcd.clear()
  local tabW = math.floor(480 / #tabs)
  for i = 1, #tabs do
    local x = (i - 1) * tabW
    local isDirtySaveTab = (tabs[i].file == "scr_commands.lua") and (ctx.dirtyList ~= nil) and (#ctx.dirtyList > 0)
    if i == currentTab then
      lcd.drawFilledRectangle(x, 0, tabW - 2, 26, SEL_BLUE or BLUE)
      lcd.drawText(x + 4, 5, tabs[i].title, WHITE + BOLD)
    else
      lcd.drawFilledRectangle(x, 0, tabW - 2, 26, isDirtySaveTab and ORANGE or DARKGREY)
      lcd.drawText(x + 4, 5, tabs[i].title, isDirtySaveTab and WHITE or LIGHTGREY)
    end
  end

  lcd.drawLine(238, 28, 238, 272, SOLID, GREY)

  lcd.drawRectangle(242, 192, 236, 78, GREY)
  lcd.drawText(246, 194, L.rp_feedback or "RP2040 Rueckmeldung:", SMLSIZE + YELLOW)
  for i = 1, #ctx.logs do
    lcd.drawText(246, 196 + (i * 14), ctx.logs[i], SMLSIZE + WHITE)
  end
end

local function init()
  local numChunk, numErr = loadScript(BASE_PATH .. "num_widget.lua")
  if numChunk then
    ctx.NumEditor = numChunk()
  else
    ctx.addLog("NUM: " .. tostring(numErr))
  end

  local selChunk = loadScript(BASE_PATH .. "select_widget.lua")
  if selChunk then
    ctx.SelectWidget = selChunk()
  end

  local defChunk, err = loadScript(BASE_PATH .. "params_def.lua")
  if defChunk then
    ctx.params = defChunk() or {}
    buildCategories()
    ctx.addLog(string.format(L.log_list_fmt or "Liste geladen (%d)", #ctx.params))
  else
    ctx.addLog("ERR: " .. tostring(err))
  end

  switchTab(1)
end

local function run(event, touchState)
  if event == EVT_EXIT_BREAK then return 2 end

  pollCrsf()
  pollSport()
  processSportTxQueue()

  if event == EVT_PAGE_BREAK then
    switchTab(currentTab + 1)
  elseif event == EVT_PAGE_LONG then
    switchTab(currentTab - 1)
  elseif touchState and event == EVT_TOUCH_TAP and touchState.y <= 26 then
    local clickedTab = math.floor(touchState.x / math.floor(480 / #tabs)) + 1
    if clickedTab < 1 then clickedTab = 1 end
    if clickedTab > #tabs then clickedTab = #tabs end
    switchTab(clickedTab)
  end

  -- Physische PAGE-Tasten (Tab vor / zurueck)
  if event == EVT_VIRTUAL_NEXT_PAGE or event == EVT_PAGEDN_BREAK then
    switchTab((currentTab % #tabs) + 1)
    if ctx.feedback then ctx.feedback("send") end
  elseif event == EVT_VIRTUAL_PREV_PAGE or event == EVT_PAGEUP_BREAK then
    switchTab(((currentTab - 2) % #tabs) + 1)
    if ctx.feedback then ctx.feedback("send") end
  end

  drawShell()

  if activeScreen and activeScreen.draw then
    activeScreen.draw()
  else
    lcd.drawText(15, 60, L.scr_missing or "Screen-Datei fehlt:", RED)
    lcd.drawText(15, 85, tabs[currentTab].file, WHITE)
  end

  if activeScreen and activeScreen.handleInput then
    activeScreen.handleInput(event, touchState)
  end

  if ctx.requestExit then
    return 2
  end

  return 0
end

return { init = init, run = run }
