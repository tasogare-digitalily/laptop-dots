--!nonstrict
-- Drawn as a character, since text is moved onto whole pixels and boxes aren't.
local px = require("./pixels.luau")
function update()
  noctalia.setUpdateInterval(3600000) -- never changes
  barWidget.render(px.text("│", "outline"))
end
