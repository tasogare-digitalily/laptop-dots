--!nonstrict
-- Old School RuneScape total level, dim while it can't be checked. osrs-fetch.luau does the looking up.
local px = require("./pixels.luau")

local function render(osrs)
  osrs = osrs or {}
  local overall = osrs.skills and osrs.skills[1]
  px.button("stats", (osrs.error or not overall) and "outline" or "on_surface", overall and tostring(overall.level) or nil)
  local rows = {}
  if overall then
    table.insert(rows, { "Total level", tostring(overall.level) })
    table.insert(rows, { "Total XP", string.format("%.1fM", overall.xp / 1e6) })
  end
  local task = osrs.slayer
  if task and (tonumber(task.amount) or 0) > 0 then table.insert(rows, { "Slayer", task.amount .. " " .. (task.taskName or "left") }) end
  if osrs.error then table.insert(rows, { "Hiscores", osrs.error }) end
  barWidget.setTooltip(#rows > 0 and rows or "Old School RuneScape")
end

noctalia.state.watch("osrs", render)
render(noctalia.state.get("osrs"))
