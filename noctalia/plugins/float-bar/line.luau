--!nonstrict
function update()
  noctalia.setUpdateInterval(3600000) -- never changes
  barWidget.render(ui.box({ width = 1, height = 14, fill = "outline" }))
end
