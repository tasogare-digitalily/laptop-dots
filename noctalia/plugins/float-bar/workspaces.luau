--!nonstrict
local px = require("./pixels.luau")
local snap = px.snap
-- Workspaces for the Float bar (Hyprland).
local list, active = {}, nil
local urgent = {} -- window address -> true, until its workspace is opened
local calling = {} -- workspace id -> true, for the windows above

-- fill and text colour of a workspace: the open one, one that wants attention, or neither
local function colors(ws)
  if ws.id == active then return "primary", "on_primary" end
  if calling[ws.id] then return "tertiary", "on_tertiary" end
  return nil, "on_surface_variant"
end

local function go(id)
  noctalia.runAsync({ "hyprctl", "dispatch", "hl.dsp.focus({ workspace = " .. id .. " })" })
end

local function render()
  local tiles = {}
  local many = #list > 9 -- narrower, so ten still fit before the music
  local width, open = many and 22 or 26, many and 28 or 32
  for _, ws in list do
    local fill, text = colors(ws)
    table.insert(tiles, ui.row({
      key = tostring(ws.id), width = snap(ws.id == active and open or width), height = snap(16), radius = snap(5), align = "center", justify = "center",
      fill = fill, onClick = function() go(ws.id) end,
    }, {
      ui.label({ text = ws.name, fontSize = px.font(14), color = text }),
    }))
  end
  barWidget.render(ui.row({ gap = many and 0 or snap(2), align = "center" }, tiles))
end

local function refresh()
  noctalia.runAsync("hyprctl -j workspaces; echo ,; hyprctl -j monitors; echo ,; hyprctl -j clients", function(r)
    local data = r.exitCode == 0 and noctalia.json.decode("[" .. r.stdout .. "]")
    if not data then return end
    local output, found = barWidget.outputName(), {}
    for _, ws in data[1] do
      -- scratchpads have no id, or a negative one
      if type(ws.id) == "number" and ws.id > 0 and (output == nil or ws.monitor == output) then
        table.insert(found, { id = ws.id, name = ws.name })
      end
    end
    table.sort(found, function(a, b) return a.id < b.id end)
    for _, m in data[2] do if m.name == output or output == nil then active = m.activeWorkspace.id end end
    list = found
    local shown, still = {}, {}
    for _, m in data[2] do shown[m.activeWorkspace.id] = true end
    calling = {}
    for _, w in data[3] do
      local address = tostring(w.address):gsub("^0x", "")
      -- an app on a scratchpad has no workspace number, so there's no tile to light up
      if urgent[address] and type(w.workspace.id) == "number" and not shown[w.workspace.id] then
        still[address] = true
        calling[w.workspace.id] = true
      end
    end
    urgent = still
    render()
  end)
end

noctalia.compositor.subscribe({}, function(event, data)
  if event == "urgent" then
    urgent[(tostring(data):gsub("^0x", ""))] = true
    refresh()
  elseif event == "reset" or event:find("workspace") or event == "focusedmon" or event == "closewindow" then refresh() end
end)

function onScroll(_, steps)
  for i, ws in list do
    if ws.id == active then
      local target = list[i + (steps > 0 and 1 or -1)]
      if target then go(target.id) end
      return
    end
  end
end

function update()
  noctalia.setUpdateInterval(30000) -- events do the work; this only catches missed ones
  refresh()
end
