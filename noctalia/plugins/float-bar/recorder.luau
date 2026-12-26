--!nonstrict
-- Screen recorder button, red while recording. The screen_recorder plugin does the work.
local px = require("./pixels.luau")

local function send(event)
  noctalia.runAsync({ "noctalia", "msg", "plugin", "noctalia/screen_recorder:service", "all", event })
end

local function render(recording)
  px.button("video", recording and "error" or "on_surface")
  barWidget.setTooltip(recording and "Recording, click to stop" or "Record the screen")
end

function update()
  noctalia.setUpdateInterval(3000)
  noctalia.processMatches(function(mentioned)
    if not mentioned then render(false) return end
    -- something has that name on its command line; make sure it's the recorder itself
    noctalia.runAsync({ "pgrep", "-f", "^([^ ]*/)?gpu-screen-recorder .*-w " }, function(r) render(r.exitCode == 0) end)
  end, "gpu-screen-recorder")
end

function onClick() send("toggle") end
