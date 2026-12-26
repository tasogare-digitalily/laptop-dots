--!nonstrict
-- Bluetooth: dim when off, coloured when something is connected.
local px = require("./pixels.luau")

local function read()
  noctalia.runAsync("noctalia msg bluetooth-status; bluetoothctl devices Connected", function(r)
    local names = {}
    for name in r.stdout:gmatch("Device %S+ ([^\n]+)") do table.insert(names, name) end
    local on = r.stdout:sub(1, 2) == "on"
    px.button("bluetooth", #names > 0 and "primary" or on and "on_surface" or "outline")
    barWidget.setTooltip(#names > 0 and table.concat(names, ", ") or on and "Bluetooth on" or "Bluetooth off")
  end)
end

noctalia.runStream("while :; do echo Powered; gdbus monitor --system --dest org.bluez 2>/dev/null; sleep 5; done", function(line)
  if line:find("Powered", 1, true) or line:find("'Connected'", 1, true) then read() end
end)
