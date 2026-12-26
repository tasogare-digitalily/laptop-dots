--!nonstrict
-- Skills, slayer task and most killed bosses. Sizes are in real pixels, as in repo-stats, to keep Cozette sharp.
local STALE_S = 300
local BOSSES = 5
-- the order of the game's own skills tab
local SKILLS = {
  { "Attack", "Hitpoints", "Mining" },
  { "Strength", "Agility", "Smithing" },
  { "Defence", "Herblore", "Fishing" },
  { "Ranged", "Thieving", "Cooking" },
  { "Prayer", "Crafting", "Firemaking" },
  { "Magic", "Fletching", "Woodcutting" },
  { "Runecraft", "Slayer", "Farming" },
  { "Construction", "Hunter", "Sailing" },
}

local icons = require("./skills.luau")
local family = noctalia.loadFont("icons/SkillIcons17.ttf")

local scale = 1
local function readScale()
  local focused = noctalia.focusedOutputName()
  for _, output in ipairs(noctalia.outputs()) do
    if output.name == focused then scale = output.scaleFactor or 1 end
  end
end
local function size(n) return n * (scale >= 2 and math.floor(scale) or 1) / scale end
-- for text: the shell's own font_scale multiplies it, so that's undone here
local function font(n) return size(n) / (noctalia.getSetting("accessibility.font_scale") or 1) end

local function ago(at)
  local s = math.max(0, os.time() - at)
  if s < 60 then return "just now" end
  if s < 3600 then return s // 60 .. "m ago" end
  if s < 86400 then return s // 3600 .. "h ago" end
  return s // 86400 .. "d ago"
end

local function commas(n)
  local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""))
end

local function text(value, color, props)
  props = props or {}
  props.text, props.color, props.fontSize, props.maxLines = value, color, font(13), 1
  props.fontFamily = "CozetteJP"
  return ui.label(props)
end

local function line(key, label, value)
  return ui.row({ key = key, height = size(17), gap = size(8), align = "center" }, {
    text(label, "on_surface_variant", { flexGrow = 1 }), text(value, "on_surface"),
  })
end

local function card(key, title, rows)
  table.insert(rows, 1, ui.row({ key = "title", height = size(16), align = "center" }, { text(title, "primary") }))
  return ui.column({ key = key, gap = size(6), padding = size(12), radius = size(10), fill = "surface_container/0.6" }, rows)
end

-- One tile per skill with its icon and level, then a line that names the one under the pointer.
local hovered = nil
local draw
local function hover(state, key)
  if state == "true" then hovered = key elseif hovered == key then hovered = nil else return end
  draw()
end

local function skills(osrs)
  local by = {}
  for _, s in ipairs(osrs.skills) do by[s.name] = s end
  local rows = {}
  for i, names in ipairs(SKILLS) do
    local cells = {}
    for j, name in ipairs(names) do
      local level = by[name] and by[name].level or 0
      cells[j] = ui.row({
        key = name, width = size(93), height = size(27), paddingH = size(14), align = "center", justify = "space_between",
        radius = size(4), fill = hovered == name and "surface_container_highest" or "surface_container_highest/0.6", onHover = hover,
      }, {
        ui.row({ width = size(17), justify = "center" }, {
          ui.label({ text = icons[name:lower()], fontFamily = family, fontSize = font(17), color = "on_surface_variant" }),
        }),
        text(level > 0 and tostring(level) or "-", level >= 99 and "primary" or "on_surface"),
      })
    end
    rows[i] = ui.row({ key = "skills" .. i, height = size(27), gap = size(6), align = "center" }, cells)
  end
  local skill = hovered and by[hovered]
  table.insert(rows, skill and line("detail", skill.name, commas(math.max(0, skill.xp)) .. " XP")
    or line("detail", "Total level", commas(osrs.skills[1].level)))
  return rows
end

function draw()
  local osrs = noctalia.state.get("osrs") or { skills = {}, bosses = {}, at = 0, loading = true }
  local children = {}
  local overall = osrs.skills[1]
  if overall then
    table.insert(children, card("account", osrs.name or "Account", {
      line("xp", "Total XP", commas(overall.xp)),
      line("rank", "Rank", overall.rank > 0 and commas(overall.rank) or "unranked"),
    }))
    table.insert(children, card("skills", "Skills", skills(osrs)))
  end
  local task = osrs.slayer
  if task and task.streak then
    local left = tonumber(task.amount) or 0
    table.insert(children, card("slayer", "Slayer", {
      line("task", left > 0 and task.taskName or "No task", left > 0 and string.format("%d of %d left", left, tonumber(task.initialAmount) or left) or ""),
      line("streak", "Streak", commas(task.streak)),
      line("points", "Points", commas(tonumber(task.points) or 0)),
    }))
  end
  if #osrs.bosses > 0 then
    local rows = {}
    for i = 1, math.min(BOSSES, #osrs.bosses) do
      rows[i] = line("boss" .. i, osrs.bosses[i].name, commas(osrs.bosses[i].kills))
    end
    table.insert(children, card("bosses", "Most killed", rows))
  end
  local updated = osrs.at > 0 and ago(osrs.at)
  local status = osrs.error and osrs.error .. (updated and ", " .. updated or "") or updated and "updated " .. updated or "loading…"
  table.insert(children, ui.row({ key = "footer", height = size(28), gap = size(8), paddingH = size(14), align = "center" }, {
    text(status, osrs.error and "error" or "on_surface_variant", { flexGrow = 1 }),
    ui.button({
      key = "refresh", glyph = "refresh", variant = "ghost", controlSize = "sm", width = size(28), height = size(28), glyphSize = size(16),
      enabled = not osrs.loading and osrs.name ~= nil,
      onClick = function() noctalia.state.set("osrs-refresh", noctalia.nowMs()) end,
    }),
  }))
  panel.render(ui.column({ gap = size(10) }, children))
end

function onOpen()
  readScale()
  hovered = nil
  draw()
  local osrs = noctalia.state.get("osrs")
  if osrs and os.time() - osrs.at > STALE_S then noctalia.state.set("osrs-refresh", noctalia.nowMs()) end
end

noctalia.state.watch("osrs", draw)
