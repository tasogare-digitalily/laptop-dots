--!nonstrict
-- Updates waiting. The arch-updater plugin does the checking; this reads the package list its check leaves behind.
local px = require("./pixels.luau")
local DB = "/tmp/checkup-db-"
local COUNT = [[
export LC_ALL=C
count() { grep -v '\[ignored\]' | grep -c .; }
echo "pacman=$(pacman -Qu --dbpath "]] .. DB .. [[$(id -u)" 2>/dev/null | count)"
if command -v yay >/dev/null; then
  err=$(mktemp); out=$(yay -Qua 2>"$err") || [ ! -s "$err" ] && echo "aur=$(printf '%s\n' "$out" | count)"; rm -f "$err"
fi
if command -v flatpak >/dev/null; then
  out=$(flatpak remote-ls --updates --columns=application 2>/dev/null) && echo "flatpak=$(printf '%s\n' "$out" | count)"
fi
[ -d "/usr/lib/modules/$(uname -r)" ] && echo reboot=0 || echo reboot=1]]
local counts = { pacman = 0, aur = 0, flatpak = 0, reboot = 0 } -- a source that can't be reached keeps its last count
local seen, countedAt, counting = nil, 0, false
local uid = nil

local function render()
  local total = counts.pacman + counts.aur + counts.flatpak
  local color = counts.reboot == 1 and "warning" or total > 0 and "error" or "on_surface"
  px.button("package", color, total > 0 and tostring(total) or nil)
  local rows = {}
  for _, source in { { "Pacman", counts.pacman }, { "AUR", counts.aur }, { "Flatpak", counts.flatpak } } do
    if source[2] > 0 then table.insert(rows, { source[1], tostring(source[2]) }) end
  end
  if counts.reboot == 1 then table.insert(rows, { "Kernel", "restart to finish updating" }) end
  barWidget.setTooltip(#rows > 0 and rows or "Up to date")
end

local function count()
  if counting then return end
  counting, countedAt = true, os.time()
  counting = noctalia.runAsync(COUNT, function(r)
    counting = false
    for key, n in r.stdout:gmatch("(%a+)=(%d+)") do counts[key] = tonumber(n) end
    render()
  end, 60000)
end

-- changes when a check finds a new list, or a package is installed, updated or removed
local function stamp()
  local list = noctalia.fileInfo(DB .. uid .. "/sync")
  local installed = noctalia.fileInfo("/var/lib/pacman/local")
  return (list and list.mtime or 0) .. " " .. (installed and installed.mtime or 0)
end

function update()
  noctalia.setUpdateInterval(uid and 15000 or 200)
  if not uid then return end
  local now = stamp()
  if now ~= seen or os.time() - countedAt >= 3600 then
    seen = now
    count()
  end
end

function onRightClick()
  noctalia.runAsync({ "noctalia", "msg", "plugin", "yuuto/arch-updater:service", "all", "check" })
  count()
end

noctalia.runAsync({ "id", "-u" }, function(r) uid = r.stdout:match("%d+") end)
render()
