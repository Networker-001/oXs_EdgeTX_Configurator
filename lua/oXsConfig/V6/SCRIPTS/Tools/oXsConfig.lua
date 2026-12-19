-- /SCRIPTS/TOOLS/oXsConfig.lua
local mainChunk = loadScript("/SCRIPTS/TOOLS/oXsConfig/main.lua")
if mainChunk then
  return mainChunk()
else
  return {
    run = function()
      lcd.clear()
      lcd.drawText(10, 10, "Fehler: main.lua nicht gefunden!", RED)
      return 0
    end
  }
end
