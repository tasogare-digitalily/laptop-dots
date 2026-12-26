--!nonstrict
-- An icon that never changes. What it does is in [widget.<name>.actions].
local px = require("./pixels.luau")
function update()
  noctalia.setUpdateInterval(3600000)
  px.button(noctalia.getConfig("icon"), "on_surface")
  barWidget.setTooltip(noctalia.getConfig("tooltip"))
end
