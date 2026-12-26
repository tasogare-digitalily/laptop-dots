--!nonstrict
-- Drop-down terminal button: coloured while it's open, dim when it isn't running.
-- Click toggles it, scroll resizes it, middle click moves it to the other edge.
local px = require("./pixels.luau")
local RUN = (noctalia.getenv("XDG_RUNTIME_DIR") or "") .. "/dropkitty"
local HELPER = noctalia.expandPath("~/.local/state/noctalia/plugins/materialized/community/dropkitty/bin/dropkitty")
local shown = nil

function update()
  noctalia.setUpdateInterval(1000)
  local running = false
  for _, name in noctalia.listDir(RUN) or {} do running = running or name:find("^kitty%-") ~= nil end
  local open = running and (noctalia.readFile(RUN .. "/state") or ""):find("visible=1", 1, true) ~= nil
  local state = open and "primary" or running and "on_surface" or "outline"
  if state == shown then return end
  shown = state
  px.button("terminal", state)
  barWidget.setTooltip(open and "Terminal open" or running and "Terminal hidden" or "Terminal not running")
end

local function call(...) noctalia.runAsync({ HELPER, ... }) end
function onClick() call("toggle") end
function onMiddleClick() call("position") end
function onScroll(axis, steps)
  if axis == "vertical" then call(steps < 0 and "grow" or "shrink", tostring(math.min(90, math.abs(steps) * 5))) end
end
