--!nonstrict
local days = { ["0"] = "日", ["1"] = "月", ["2"] = "火", ["3"] = "水", ["4"] = "木", ["5"] = "金", ["6"] = "土" }

function update()
  noctalia.setUpdateInterval(1000)
  local date = string.format("%d月%d日(", tonumber(noctalia.formatTime("%m")), tonumber(noctalia.formatTime("%d")))
  local function part(text, color) return ui.label({ text = text, fontSize = 14, color = color }) end
  barWidget.render(ui.row({ gap = 8, align = "center" }, {
    part(noctalia.formatTime("%H:%M"), "on_surface"),
    ui.box({ width = 3, height = 3, radius = 1.5, fill = "outline" }), -- dot between time and date
    ui.row({ align = "center" }, {
      part(date, "on_surface_variant"),
      part(days[noctalia.formatTime("%w")] or "", "primary"),
      part(")", "on_surface_variant"),
    }),
  }))
end
