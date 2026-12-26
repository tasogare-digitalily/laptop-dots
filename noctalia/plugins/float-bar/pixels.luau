--!nonstrict
-- Cozette is a pixel font: it's sharp only at 13 real pixels, or a multiple, starting on a whole one.
-- These keep sizes near what was asked for and on whole pixels of the screen the bar is on.
local M = {}

-- looked up once a minute at most, as every size needs it
local known, readAt = nil, 0
function M.scale()
  if known and noctalia.nowMs() - readAt < 60000 then return known end
  local name = barWidget.outputName()
  known, readAt = nil, noctalia.nowMs()
  for _, output in ipairs(noctalia.outputs()) do
    if output.name == name then known = output.scaleFactor end
  end
  return known or 1
end

function M.snap(n)
  local scale = M.scale()
  return math.round(n * scale) / scale
end

-- an even number of pixels, for something centred on the bar
function M.even(n)
  local scale = M.scale()
  return math.round(n * scale / 2) * 2 / scale
end

-- how wide one of Cozette's own pixels is, for text of about this size
function M.dot(n)
  local scale = M.scale()
  return math.max(1, math.round(n * scale / 13)) / scale
end

-- text size: 14 gives 13 on an unscaled screen. The bar's and the shell's font_scale multiply it, so they're undone here.
function M.font(n)
  local bar, shell = noctalia.getSetting("bar.float.font_scale") or 1, noctalia.getSetting("accessibility.font_scale") or 1
  return 13 * M.dot(n) / (bar * shell)
end

function M.text(text, color)
  return ui.label({ text = text, fontSize = M.font(14), color = color })
end

-- one of the drawings in icons/icons.txt
local icons = require("./icons.luau")
local family = noctalia.loadFont("icons/FloatIcons.ttf")
function M.icon(name, color)
  return ui.label({ text = icons[name] or "?", fontFamily = family, fontSize = M.font(14), color = color })
end

-- an icon, with a number after it if there is one
function M.button(name, color, text)
  local parts = { M.icon(name, color) }
  if text then table.insert(parts, M.text(text, color)) end
  barWidget.render(ui.row({ gap = M.snap(5), align = "center" }, parts))
end

return M
