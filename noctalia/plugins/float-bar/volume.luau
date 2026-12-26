--!nonstrict
-- Speaker volume, red while muted.
local px = require("./pixels.luau")
local reading, again = false, false

local function read()
  if reading then again = true return end
  reading = noctalia.runAsync({ "wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@" }, function(r)
    reading = false
    local volume = tonumber(r.stdout:match("Volume: ([%d.]+)"))
    local muted = volume == nil or r.stdout:find("MUTED", 1, true) ~= nil
    local percent = volume and math.round(volume * 100)
    px.button(muted and "volume-mute" or percent < 50 and "volume-low" or "volume", muted and "error" or "on_surface",
      percent and percent .. "%" or nil)
    barWidget.setTooltip(volume == nil and "No speaker" or muted and "Muted" or "Volume " .. percent .. "%")
    if again then again = false; read() end
  end)
end

-- pactl prints a line for each change, and stops if the sound server restarts
noctalia.runStream("while :; do echo server; LC_ALL=C pactl subscribe 2>/dev/null; sleep 2; done", function(line)
  if line:find("server", 1, true) or line:find("on sink #", 1, true) then read() end
end)
