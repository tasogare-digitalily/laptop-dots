--!nonstrict
local px = require("./pixels.luau")
local snap = px.snap
local art, artUrl = nil, nil

-- Covers are web links for most players, so keep the current one as a file.
local function fetchArt(url)
  if url == artUrl then return end
  artUrl, art = url, nil
  if url:sub(1, 7) == "file://" then
    art = noctalia.string.urlDecode(url:sub(8))
  elseif url:sub(1, 4) == "http" then
    local dir = noctalia.pluginDataDir()
    local name = "cover-" .. string.gsub(url, "[^%w]", ""):sub(-40)
    for _, old in noctalia.listDir(dir) or {} do
      if old:find("cover-", 1, true) == 1 and old ~= name then noctalia.removeFile(dir .. "/" .. old) end
    end
    if noctalia.fileExists(dir .. "/" .. name) then
      art = dir .. "/" .. name
    else
      noctalia.download(url, dir .. "/" .. name, function(ok)
        if ok and artUrl == url then art = dir .. "/" .. name; update() end
      end)
    end
  end
end

local function cover(size, radius)
  if art then return ui.image({ path = art, width = size, height = size, radius = radius or size / 2, fit = "cover" }) end
  return ui.row({ width = size, height = size, radius = radius or size / 2, fill = "secondary", align = "center", justify = "center" }, {
    ui.glyph({ name = "music", size = size * 0.5, color = "on_secondary" }),
  })
end

local function time(ms)
  local s = math.floor(ms / 1000)
  return string.format("%d:%02d", s // 60, s % 60)
end

-- A title too long for its space scrolls while the song plays: it rests for a moment, then
-- goes round once. Two copies follow each other, so the loop has no jump.
local TITLE, GAP, SPEED, REST_MS = 136, 40, 30, 2500 -- pixels, pixels a second
local player, readAt = nil, 0
local scrolling, startedAt = nil, 0

-- Room for the title on one line. At 13 pixels tall Cozette is 6 wide and Japanese 12.
-- A little too much only widens the gap.
local function titleWidth(text)
  local w = 0
  for _, c in utf8.codes(text) do w += c < 0x250 and 6 or 12 end
  return snap(w * px.dot(14) + 2)
end

local function title(p, playing)
  local width = titleWidth(p.title)
  if not playing or width <= TITLE then
    scrolling = nil
    return ui.label({ key = "still", text = p.title, fontSize = px.font(14), color = "on_surface", maxWidth = snap(TITLE), maxLines = 1 })
  end
  if scrolling ~= p.title then scrolling, startedAt = p.title, noctalia.nowMs() end
  local period = width + GAP
  local at = (noctalia.nowMs() - startedAt) % (REST_MS + period / SPEED * 1000)
  local x = snap(-math.max(0, at - REST_MS) / 1000 * SPEED)
  local function copy(key)
    return ui.label({ key = key, text = p.title, fontSize = px.font(14), color = "on_surface", width = width, maxLines = 1 })
  end
  return ui.row({ key = "moving", width = snap(TITLE), height = snap(20), clip = true, align = "center" }, {
    ui.row({ key = "copies", width = snap(period + width), height = snap(20), gap = snap(GAP), align = "center", translateX = x }, { copy("a"), copy("b") }),
  })
end

function update()
  if not player or noctalia.nowMs() - readAt >= 1000 then
    player, readAt = noctalia.mediaPlayer(), noctalia.nowMs()
    barWidget.setVisible(player ~= nil)
    if player then fetchArt(player.artUrl) end
  end
  local p = player
  if not p then
    noctalia.setUpdateInterval(1000)
    return
  end

  local playing = p.status == "Playing"
  local artist = table.concat(p.artists, ", ")
  local done = p.lengthMs > 0 and math.clamp(p.positionMs / p.lengthMs, 0, 1) or 0

  local titleView = title(p, playing)
  noctalia.setUpdateInterval(scrolling and 33 or 1000)

  local width, tall = px.even(300), noctalia.getSetting("bar.float.thickness") or 32
  barWidget.render(ui.column({ width = width, height = snap(tall), justify = "end" }, { -- fixed width, so it stays centred
    ui.row({ width = width, height = snap(tall - 4), gap = snap(9), paddingH = snap(8), align = "center" }, {
      cover(snap(18), snap(5)),
      titleView,
      ui.label({ text = artist, fontSize = px.font(14), color = "on_surface_variant", maxWidth = snap(68), maxLines = 1 }),
      ui.box({ flexGrow = 1, height = 1 }),
      ui.label({ text = time(p.positionMs), fontSize = px.font(14), color = "on_surface_variant" }),
      ui.row({ height = snap(tall - 4), align = "center", onClick = function() noctalia.runAsync({ "noctalia", "msg", "media", "toggle" }) end }, {
        px.icon(playing and "pause" or "play", "on_surface"),
      }),
    }),
    ui.row({ width = width, height = snap(2), paddingH = snap(8) }, {
      ui.progress({ progress = done, width = width - 2 * snap(8), height = snap(2), radius = 1, fill = "primary", track = "surface_container_highest" }),
    }),
  }))
end
