--!nonstrict
local function render(stats)
  barWidget.setGlyph("brand-github")
  local rows = {}
  for _, r in ipairs(stats and stats.repos or {}) do
    table.insert(rows, { r.name, string.format("%d issues, %d PRs", r.issues, r.prs) })
  end
  barWidget.setTooltip(#rows > 0 and rows or (stats and stats.error or "GitHub"))
end

noctalia.state.watch("stats", render)
render(noctalia.state.get("stats"))
