--!nonstrict
local STALE_S = 60

-- Cozette is a pixel font: it's sharp only when it is 13 real pixels tall and starts on a whole one.
-- So every size here is in real pixels, and px() turns them into the units the screen's scale needs.
local scale = 1
local function px(n) return n / scale end
local function readScale()
  local focused = noctalia.focusedOutputName()
  for _, output in ipairs(noctalia.outputs()) do
    if output.name == focused then scale = output.scaleFactor or 1 end
  end
end
-- 13 real pixels, or 26 on a screen of 2x and up
local function unit() return scale >= 2 and math.floor(scale) or 1 end
local function size(n) return px(n * unit()) end
-- for text: the shell's own font_scale multiplies it, so that's undone here
local function font(n) return size(n) / (noctalia.getSetting("accessibility.font_scale") or 1) end

local CHECKS = {
  SUCCESS = { glyph = "circle-check", color = "primary", text = "Checks passed" },
  FAILURE = { glyph = "circle-x", color = "error", text = "Checks failed" },
  ERROR = { glyph = "circle-x", color = "error", text = "Checks failed" },
  PENDING = { glyph = "clock", color = "tertiary", text = "Checks running" },
  EXPECTED = { glyph = "clock", color = "tertiary", text = "Checks waiting" },
}

local function open(url)
  return function()
    noctalia.runAsync({ "xdg-open", url })
    panel.close()
  end
end

local function ago(at)
  if not at then return "" end
  local s = math.max(0, os.time() - at)
  if s < 60 then return "just now" end
  if s < 3600 then return s // 60 .. "m ago" end
  if s < 86400 then return s // 3600 .. "h ago" end
  return s // 86400 .. "d ago"
end

local function text(value, color, props)
  props = props or {}
  props.text, props.color, props.fontSize, props.maxLines = value, color, font(13), 1
  props.fontFamily = "CozetteJP"
  return ui.label(props)
end

-- Noctalia draws its own tooltips at a size this font blurs at, so the panel draws them itself.
-- They float over the panel from a row of no height at its very end, which needs every height to be known.
local TITLE, COUNT, LINE, GAP, PAD, CARD_GAP, FOOTER = 16, 29, 17, 8, 12, 10, 28
local ROWS = PAD + TITLE + GAP + COUNT + GAP
local CARD = ROWS + 3 * LINE + 2 * GAP + PAD
local CONTENT = 252 -- the panel's width in plugin.toml without its padding
local TIP_LINE = 15
local hovered, tips = nil, {}
local draw

-- Adds a tooltip to a node's props; top and height are where the node sits in the panel.
local function tipped(props, tooltip, top, height)
  if not tooltip then return props end
  tips[props.key] = { text = tooltip, top = top, height = height }
  props.onHover = function(state, key)
    if state == "true" then hovered = key elseif hovered == key then hovered = nil else return end
    draw()
  end
  return props
end

local function wrap(value, limit)
  local lines = {}
  for paragraph in string.gmatch(value, "[^\n]+") do
    local current = ""
    for word in string.gmatch(paragraph, "%S+") do
      while utf8.len(word) and utf8.len(word) > limit do
        if current ~= "" then table.insert(lines, current) current = "" end
        local cut = utf8.offset(word, limit + 1)
        table.insert(lines, string.sub(word, 1, cut - 1))
        word = string.sub(word, cut)
      end
      local joined = current == "" and word or current .. " " .. word
      if (utf8.len(joined) or #joined) > limit then
        table.insert(lines, current)
        current = word
      else
        current = joined
      end
    end
    if current ~= "" then table.insert(lines, current) end
  end
  return lines
end

local function popup(total)
  local tip = hovered and tips[hovered]
  if not tip then return nil end
  local width = math.floor(CONTENT * scale / unit())
  local labels = {}
  for i, value in ipairs(wrap(tip.text, (width - 22) // 6)) do
    labels[i] = ui.row({ key = "tip" .. i, height = size(TIP_LINE), align = "center" }, { text(value, "on_surface") })
  end
  local height = #labels * TIP_LINE + 16
  local top = tip.top + tip.height + 4
  if top + height > total then top = tip.top - 4 - height end
  return ui.column({
    key = "popup", width = size(width), height = size(height), paddingH = size(10), paddingV = size(8), radius = size(6),
    fill = "surface", border = "outline", borderWidth = size(1), translateY = size(top - total),
  }, labels)
end

local function count(key, glyph, n, word, url, tooltip, top)
  return ui.row(tipped({ key = key, height = size(COUNT), flexGrow = 1, gap = size(8), paddingH = size(10), radius = size(8), align = "center", fill = "surface_container_highest/0.6", onClick = open(url) }, tooltip, top, COUNT), {
    ui.glyph({ name = glyph, size = size(18), color = "primary" }),
    text(tostring(n), "on_surface"),
    text(word, "on_surface_variant"),
  })
end

-- label, value, then small extras and the age on the right
local function line(key, top, label, value, at, url, tooltip, extras)
  local children = { ui.row({ width = size(76) }, { text(label, "on_surface_variant") }), text(value, "on_surface", { flexGrow = 1 }) }
  for _, extra in ipairs(extras or {}) do table.insert(children, extra) end
  if at then table.insert(children, text(ago(at), "on_surface_variant")) end
  return ui.row(tipped({ key = key, height = size(LINE), gap = size(8), paddingH = size(2), align = "center", onClick = url and open(url) or nil }, tooltip, top, LINE), children)
end

local function branch(key, top, label, tip, value, note)
  if not tip then return line(key, top, label, "no branch") end
  local checks = CHECKS[tip.checks]
  local tooltip = tip.title
  if note then tooltip = tooltip .. "\n" .. note end
  if checks then tooltip = tooltip .. "\n" .. checks.text end
  return line(key, top, label, value, tip.at, tip.url, tooltip, checks and { ui.glyph({ name = checks.glyph, size = size(16), color = checks.color }) })
end

-- What main holds: work waiting for a release, or, in a repo without releases, what the last merge brought in.
local function onMain(r)
  local waiting = r.release and r.release.waiting
  if waiting == 0 then return "all released" end
  if waiting then return waiting .. " unreleased", waiting .. " commits not in a release yet" end
  if r.merged then return r.merged .. " commits", r.merged .. " commits in the last merge" end
  return "merged"
end

local function card(r, top)
  local rowTop = top + ROWS
  local release = r.release
  local version = release and (release.codename and string.format("%s (%s)", release.version, release.codename) or release.version)
  local rows = {
    release and line(r.name .. "/release", rowTop, "release", version, release.at, release.url) or line(r.name .. "/release", rowTop, "release", "none yet"),
    branch(r.name .. "/main", rowTop + LINE + GAP, "main", r.main, onMain(r)),
    branch(r.name .. "/develop", rowTop + 2 * (LINE + GAP), "develop", r.develop, r.ahead > 0 and r.ahead .. " ahead" or "all in main", r.ahead > 0 and r.ahead .. " commits not in main yet" or nil),
  }
  return ui.column({ key = r.url, gap = size(GAP), padding = size(PAD), radius = size(10), fill = "surface_container/0.6" }, {
    ui.row(tipped({ key = r.name .. "/title", height = size(TITLE), gap = size(8), paddingH = size(2), align = "center", onClick = open(r.url) }, "Open on GitHub", top + PAD, TITLE), {
      text(r.name, "primary", { flexGrow = 1 }),
      ui.glyph({ name = "external-link", size = size(16), color = "on_surface_variant" }),
    }),
    ui.row({ key = "counts", gap = size(8) }, {
      count(r.name .. "/issues", "circle-dot", r.issues, "issues", r.url .. "/issues"),
      count(r.name .. "/prs", "git-pull-request", r.prs, "PRs", r.url .. "/pulls", r.drafts > 0 and string.format("%d ready, %d draft", r.prs - r.drafts, r.drafts) or nil, top + PAD + TITLE + GAP),
    }),
    ui.column({ key = "rows", gap = size(GAP) }, rows),
  })
end

function draw()
  local stats = noctalia.state.get("stats") or { repos = {}, at = 0, loading = true }
  tips = {}
  local children = {}
  for _, r in ipairs(stats.repos) do table.insert(children, card(r, #children * (CARD + CARD_GAP))) end
  local footer = #children * (CARD + CARD_GAP)
  local status = stats.error or (stats.at > 0 and "updated " .. ago(stats.at)) or "loading…"
  table.insert(children, ui.row({ key = "footer", height = size(FOOTER), gap = size(8), paddingH = size(14), align = "center" }, {
    text(status, stats.error and "error" or "on_surface_variant", { flexGrow = 1 }),
    ui.button(tipped({
      key = "refresh", glyph = "refresh", variant = "ghost", controlSize = "sm", width = size(28), height = size(28), glyphSize = size(16),
      enabled = not stats.loading,
      onClick = function() noctalia.state.set("refresh", noctalia.nowMs()) end,
    }, "Refresh", footer, FOOTER)),
  }))
  panel.render(ui.column({ gap = 0 }, {
    ui.column({ key = "content", gap = size(CARD_GAP) }, children),
    ui.row({ key = "over", height = 0.01, align = "start" }, { popup(footer + FOOTER) }),
  }))
end

function onOpen()
  readScale()
  hovered = nil
  local stats = noctalia.state.get("stats")
  draw()
  if not stats or os.time() - stats.at > STALE_S then noctalia.state.set("refresh", noctalia.nowMs()) end
end

noctalia.state.watch("stats", draw)
